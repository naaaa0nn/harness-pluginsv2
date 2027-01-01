package tx_test

import (
	"context"
	"log/slog"
	"net"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgproto3"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
)

// fault は、COMMIT が中継に届いた時に起こす障害である。
type fault struct {
	forward bool          // COMMIT を DB へ渡すか
	stop    string        // 先に別の接続で実行する、サーバーの側から止める SQL。知らせは呼び出し側へ渡す
	silent  bool          // 切らずに、応答だけを返さない
	expires time.Duration // 呼び出し側の期限
}

// relay は、DB との間に立ち、COMMIT だけに障害を起こす。
type relay struct {
	target string
	fault  fault
	admin  *pgx.Conn
	done   chan struct{} // COMMIT の扱いが済み、DB の側の結果が決まった
	once   *atomic.Bool
}

func (r relay) serve(ctx context.Context, client, database net.Conn) {
	defer client.Close()   //nolint:errcheck // 障害で先に閉じる
	defer database.Close() //nolint:errcheck // 障害で先に閉じる
	backend := pgproto3.NewBackend(client, client)
	startup, err := backend.ReceiveStartupMessage()
	if err != nil {
		return
	}
	frontend := pgproto3.NewFrontend(database, database)
	frontend.Send(startup)
	if frontend.Flush() != nil {
		return
	}
	if _, ok := startup.(*pgproto3.StartupMessage); !ok {
		return // 中断の要求を渡した
	}
	ended := make(chan struct{}) // DB からの応答を、受け終えた
	drop := make(chan struct{})
	go func() {
		defer close(ended)
		for {
			message, err := frontend.Receive()
			if err != nil {
				return
			}
			select {
			case <-drop:
				if _, ready := message.(*pgproto3.ReadyForQuery); ready {
					return
				}
				continue
			default:
			}
			if auth, ok := message.(pgproto3.AuthenticationResponseMessage); ok {
				if err := backend.SetAuthType(authType(auth)); err != nil {
					return
				}
			}
			backend.Send(message)
			if backend.Flush() != nil {
				return
			}
		}
	}()
	defer func() {
		_ = database.Close() //nolint:errcheck // 読み取り側の待機を解く
		_ = client.Close()   //nolint:errcheck // 書き込み側の待機を解く
		<-ended
	}()
	for {
		message, err := backend.Receive()
		if err != nil {
			return
		}
		if query, ok := message.(*pgproto3.Query); ok && strings.HasSuffix(query.String, "commit") && r.once.CompareAndSwap(false, true) {
			if r.fault.stop == "" {
				close(drop)
			}
			r.commit(ctx, message, frontend, ended)
			if r.fault.silent {
				client.Read(make([]byte, 1)) //nolint:errcheck // 相手が諦めて閉じるまで待つ
			}
			return
		}
		frontend.Send(message)
		if frontend.Flush() != nil {
			return
		}
	}
}

func (r relay) commit(ctx context.Context, message pgproto3.FrontendMessage, frontend *pgproto3.Frontend, ended <-chan struct{}) {
	defer close(r.done)
	if r.fault.stop != "" {
		r.admin.Exec(ctx, r.fault.stop) //nolint:errcheck // 結果は、残った行で確かめる
		<-ended                         // 止めた知らせは、呼び出し側へ渡し終えた
	}
	if r.fault.forward {
		frontend.Send(message)
		if frontend.Flush() == nil {
			<-ended
		}
	}
}

func authType(message pgproto3.AuthenticationResponseMessage) uint32 {
	switch message.(type) {
	case *pgproto3.AuthenticationSASL:
		return pgproto3.AuthTypeSASL
	case *pgproto3.AuthenticationSASLContinue:
		return pgproto3.AuthTypeSASLContinue
	case *pgproto3.AuthenticationSASLFinal:
		return pgproto3.AuthTypeSASLFinal
	default:
		return pgproto3.AuthTypeOk
	}
}

func (r relay) start(t *testing.T, url string) *pgxpool.Pool {
	t.Helper()
	listener, err := (&net.ListenConfig{}).Listen(t.Context(), "tcp", "127.0.0.1:0")
	require.NoError(t, err)
	ctx, cancel := context.WithCancel(t.Context())
	var workers sync.WaitGroup
	t.Cleanup(func() {
		cancel()
		assert.NoError(t, listener.Close())
		workers.Wait()
	})
	workers.Go(func() {
		for {
			client, err := listener.Accept()
			if err != nil {
				return
			}
			database, err := (&net.Dialer{}).DialContext(ctx, "tcp", r.target)
			if err != nil {
				_ = client.Close() //nolint:errcheck // 渡す先が無い
				continue
			}
			workers.Go(func() {
				stop := context.AfterFunc(ctx, func() {
					_ = client.Close()   //nolint:errcheck // 中継を止める
					_ = database.Close() //nolint:errcheck // 中継を止める
				})
				defer stop()
				r.serve(ctx, client, database)
			})
		}
	})
	config, err := pgxpool.ParseConfig(url)
	require.NoError(t, err)
	host, port, err := net.SplitHostPort(listener.Addr().String())
	require.NoError(t, err)
	config.ConnConfig.Host = host
	parsed, err := net.LookupPort("tcp", port)
	require.NoError(t, err)
	config.ConnConfig.Port = uint16(parsed) //nolint:gosec // LookupPort は 65535 までを返す
	config.MaxConns = 1
	pool, err := pgxpool.NewWithConfig(t.Context(), config)
	require.NoError(t, err)
	t.Cleanup(func() { integrationtest.ClosePool(t, pool) })
	return pool
}

// TestManagerRunOutcome は、PostgreSQLで、コミットの応答だけを失わせる。
func TestManagerRunOutcome(t *testing.T) {
	t.Parallel()
	const terminate = `SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = current_database() AND application_name = '%s'`
	tests := []struct {
		id          string
		name        string
		description string
		fault       fault
		wantRow     bool
	}{
		{
			id:   "b52d01",
			name: "COMMIT が届いた後に応答が失われたら、成否が不明で、行は残る",
			description: `Given: 行を一つ書いた
When: COMMIT は DB に届き、応答だけが失われて切れる
Then: 成否が不明
  And: 別の接続から行が見える`,
			fault:   fault{forward: true, stop: "", silent: false, expires: time.Minute},
			wantRow: true,
		},
		{
			id:   "b52d02",
			name: "COMMIT が届く前に切れたら、成否が不明で、行は残らない",
			description: `Given: 行を一つ書いた
When: COMMIT が DB に届く前に切れる
Then: 成否が不明
  And: 別の接続から行が見えない`,
			fault:   fault{forward: false, stop: "", silent: false, expires: time.Minute},
			wantRow: false,
		},
		{
			id:   "b52d03",
			name: "応答を待つ間に期限が切れたら、成否が不明で、行は残る",
			description: `Given: 行を一つ書いた
When: COMMIT は DB に届き、応答が無いまま期限が切れる
Then: 成否が不明
  And: 別の接続から行が見える`,
			fault:   fault{forward: true, stop: "", silent: true, expires: 4 * time.Second},
			wantRow: true,
		},
		{
			id:   "b52d04",
			name: "サーバーが接続を止めたら、成否が不明で、行は残らない",
			description: `Given: 行を一つ書いた
When: COMMIT が DB に届く前に、サーバーが接続を止め、その知らせ（57P01）が返る
Then: 成否が不明
  And: 別の接続から行が見えない`,
			fault:   fault{forward: false, stop: terminate, silent: false, expires: time.Minute},
			wantRow: false,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			admin, err := pgx.Connect(t.Context(), db.AdminURL())
			require.NoError(t, err)
			t.Cleanup(func() { assert.NoError(t, admin.Close(context.Background())) })
			table := "outcome_" + tt.id
			_, err = admin.Exec(t.Context(), "DROP TABLE IF EXISTS "+table+"; CREATE TABLE "+table+" (n int)")
			require.NoError(t, err)
			tt.fault.stop = strings.ReplaceAll(tt.fault.stop, "%s", table)
			between := relay{target: admin.PgConn().Conn().RemoteAddr().String(), fault: tt.fault, admin: admin, done: make(chan struct{}), once: &atomic.Bool{}}
			sut := tx.NewPostgresManager(between.start(t, db.AdminURL()+"&application_name="+table), slog.New(slog.DiscardHandler))
			ctx, cancel := context.WithTimeout(t.Context(), tt.fault.expires)
			defer cancel()
			calls := 0

			got, err := sut.Run(ctx, tx.Options{Isolation: tx.RepeatableRead}, func(ctx context.Context) (int, error) {
				calls++
				executor, err := rdb.ExecutorFromContext(ctx)
				if err != nil {
					return 0, err
				}
				_, err = executor.Exec(ctx, "INSERT INTO "+table+" VALUES (1)")
				return 7, err
			})

			require.ErrorIs(t, err, errors.ErrOutcomeUnknown)
			assert.Zero(t, got)
			assert.Equal(t, 1, calls)
			followup, stop := context.WithTimeout(t.Context(), 30*time.Second)
			defer stop()
			select {
			case <-between.done:
			case <-followup.Done():
				t.Fatalf("中継によるコミット応答の遮断: %v", followup.Err())
			}
			var rows int
			require.NoError(t, admin.QueryRow(followup, "SELECT count(*) FROM "+table).Scan(&rows))
			assert.Equal(t, tt.wantRow, rows == 1)
			next, err := sut.Run(followup, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (int, error) {
				return query(ctx, "SELECT 1")
			})
			require.NoError(t, err, "上限 1 の pool で次の Run が進む")
			require.Equal(t, 1, next)
		})
	}
}
