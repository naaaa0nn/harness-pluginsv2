package tx_test

import (
	"bytes"
	"context"
	"fmt"
	"log/slog"
	"net"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgproto3"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/tx"
)

// server は、コミットへの答え方だけを変える PostgreSQL の代わりである。
// answer は、何回目のコミットかを受け取り、返すメッセージと、続けて接続を切るかを返す。
type server struct {
	answer func(commit int) (reply []pgproto3.BackendMessage, hangUp bool)
}

func (s server) start(t *testing.T) *pgxpool.Pool {
	t.Helper()
	listener, err := (&net.ListenConfig{}).Listen(t.Context(), "tcp", "127.0.0.1:0")
	require.NoError(t, err)
	go func() {
		var commits atomic.Int64
		for {
			conn, err := listener.Accept()
			if err != nil {
				return
			}
			go s.serve(conn, &commits)
		}
	}()
	pool, err := pgxpool.New(t.Context(), fmt.Sprintf("postgres://u@%s/db?sslmode=disable&pool_max_conns=1", listener.Addr()))
	require.NoError(t, err)
	t.Cleanup(func() {
		pool.Close()
		assert.NoError(t, listener.Close())
	})
	return pool
}

func (s server) serve(conn net.Conn, commits *atomic.Int64) {
	defer conn.Close() //nolint:errcheck // 相手が先に閉じることがある
	backend := pgproto3.NewBackend(conn, conn)
	startup, err := backend.ReceiveStartupMessage()
	if _, ok := startup.(*pgproto3.StartupMessage); err != nil || !ok {
		return // 中断の要求には答えない
	}
	reply := []pgproto3.BackendMessage{&pgproto3.AuthenticationOk{}, &pgproto3.ReadyForQuery{TxStatus: 'I'}}
	hangUp := false
	for {
		for _, message := range reply {
			backend.Send(message)
		}
		if backend.Flush() != nil || hangUp {
			return
		}
		message, err := backend.Receive()
		if err != nil {
			return
		}
		query, ok := message.(*pgproto3.Query)
		if !ok {
			return
		}
		word := strings.ToUpper(strings.Fields(query.String)[0])
		switch {
		case strings.HasSuffix(query.String, "commit"): // SAVEPOINT を外す文と、一度に届く
			reply, hangUp = s.answer(int(commits.Add(1)))
		case word == "BEGIN":
			reply = done(word, 'T')
		default:
			reply = done(word, 'I')
		}
	}
}

func done(tag string, status byte) []pgproto3.BackendMessage {
	return []pgproto3.BackendMessage{&pgproto3.CommandComplete{CommandTag: []byte(tag)}, &pgproto3.ReadyForQuery{TxStatus: status}}
}

func refused(severity, code string) []pgproto3.BackendMessage {
	return []pgproto3.BackendMessage{&pgproto3.ErrorResponse{Severity: severity, SeverityUnlocalized: severity, Code: code}, &pgproto3.ReadyForQuery{TxStatus: 'I'}}
}

func TestManagerRun(t *testing.T) {
	t.Parallel()
	opts := tx.Options{Isolation: tx.RepeatableRead}
	tests := []struct {
		id          string
		name        string
		description string
		answer      func(commit int) ([]pgproto3.BackendMessage, bool)
		wantCommit  bool
		wantUnknown bool
		wantCalls   int
		wantErr     error
	}{
		{
			id:   "a41c07",
			name: "コミットの応答の前に切断されたら、成否が不明でやり直さない",
			description: `Given: 処理が値を返す
When: コミットを要求した後、応答の前に接続が切れる
Then: 成否が不明
  And: 処理は一度だけ呼ばれる`,
			answer:     func(int) ([]pgproto3.BackendMessage, bool) { return nil, true },
			wantCommit: false, wantUnknown: true, wantCalls: 1, wantErr: errors.ErrOutcomeUnknown,
		},
		{
			id:   "a41c08",
			name: "コミットの応答がサーバーの停止なら、成否が不明",
			description: `Given: 処理が値を返す
When: コミットを要求した後、サーバーの停止（57P01）が返って切れる
Then: 成否が不明`,
			answer:     func(int) ([]pgproto3.BackendMessage, bool) { return refused("FATAL", "57P01")[:1], true },
			wantCommit: false, wantUnknown: true, wantCalls: 1, wantErr: errors.ErrOutcomeUnknown,
		},
		{
			id:   "a41c09",
			name: "コミットの応答が結果不明（40003）なら、成否が不明",
			description: `Given: 処理が値を返す
When: コミットに 40003 が返る
Then: 成否が不明`,
			answer:     func(int) ([]pgproto3.BackendMessage, bool) { return refused("ERROR", "40003"), false },
			wantCommit: false, wantUnknown: true, wantCalls: 1, wantErr: errors.ErrOutcomeUnknown,
		},
		{
			id:   "a41c0a",
			name: "コミットで直列化に失敗したら、やり直して成立する",
			description: `Given: 処理が値を返す
When: 一度目のコミットに 40001 が返り、二度目は成功する
Then: 成立する
  And: 二度目の処理の値が返る`,
			answer: func(commit int) ([]pgproto3.BackendMessage, bool) {
				if commit == 1 {
					return refused("ERROR", "40001"), false
				}
				return done("COMMIT", 'I'), false
			},
			wantCommit: true, wantUnknown: false, wantCalls: 2, wantErr: nil,
		},
		{
			id:   "a41c10",
			name: "コミットでデッドロックと答えられても、やり直して成立する",
			description: `Given: 処理が値を返す
When: 一度目のコミットに 40P01 が返り、二度目は成功する
Then: 成立する
  And: 二度目の処理の値が返る`,
			answer: func(commit int) ([]pgproto3.BackendMessage, bool) {
				if commit == 1 {
					return refused("ERROR", "40P01"), false
				}
				return done("COMMIT", 'I'), false
			},
			wantCommit: true, wantUnknown: false, wantCalls: 2, wantErr: nil,
		},
		{
			id:   "a41c11",
			name: "競合が続いたら、上限で止めて、競合したと返す",
			description: `Given: 処理が値を返す
When: どのコミットにも 40001 が返る
Then: 同時更新で競合した
  And: 処理は十度で止まり、間を空けている`,
			answer:     func(int) ([]pgproto3.BackendMessage, bool) { return refused("ERROR", "40001"), false },
			wantCommit: false, wantUnknown: false, wantCalls: 10, wantErr: errors.ErrConflict,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			calls := 0
			sut := tx.NewPostgresManager(server{answer: tt.answer}.start(t), slog.New(slog.DiscardHandler))

			started := time.Now()

			got, err := sut.Run(t.Context(), opts, func(context.Context) (int, error) {
				calls++
				return calls, nil // 試行ごとに違う値を返し、前の試行の値と見分ける
			})

			assert.Equal(t, tt.wantCalls, calls)
			if tt.wantCalls == 10 { // 待つ幅の合計は3秒を超える。ばらつきで0.1秒を切ることは、まず無い
				assert.Greater(t, time.Since(started), 100*time.Millisecond)
			}
			assert.Equal(t, tt.wantUnknown, errors.Is(err, errors.ErrOutcomeUnknown), err)
			if tt.wantCommit {
				require.NoError(t, err)
				assert.Equal(t, tt.wantCalls, got)
				return
			}
			require.ErrorIs(t, err, tt.wantErr)
			assert.Zero(t, got)
		})
	}
}

func TestManagerRunCanceled(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id          string
		name        string
		description string
		before      bool
		wantUnknown bool
	}{
		{
			id:   "a41c0c",
			name: "コミットを要求する前の中断は、失敗が確かである",
			description: `Given: 処理が終わっている
When: コミットを要求する前に中断する
Then: 成否が不明でない失敗`,
			before: true, wantUnknown: false,
		},
		{
			id:   "a41c0d",
			name: "コミットの応答を待つ間の中断は、成否が不明",
			description: `Given: コミットを要求した
When: 応答が無いまま中断する
Then: 成否が不明`,
			before: false, wantUnknown: true,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			ctx, cancel := context.WithCancel(t.Context())
			defer cancel()
			silent := server{answer: func(int) ([]pgproto3.BackendMessage, bool) {
				cancel()
				return nil, false
			}}
			sut := tx.NewPostgresManager(silent.start(t), slog.New(slog.DiscardHandler))

			_, err := sut.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(context.Context) (int, error) {
				if tt.before {
					cancel()
				}
				return 7, nil
			})

			require.Error(t, err)
			assert.Equal(t, tt.wantUnknown, errors.Is(err, errors.ErrOutcomeUnknown), err)
		})
	}
}

func TestReadManagerRead(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id          string
		name        string
		description string
	}{
		{
			id:   "a41c0e",
			name: "コミットの応答が無ければ、読んだ値も、成否不明の印も返さない",
			description: `Given: 何も変えない読み取り
When: COMMIT を受け取ると接続を切るサーバーから読む
Then: いまは利用できない
  And: 成否が不明ではない`,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			lost := server{answer: func(int) ([]pgproto3.BackendMessage, bool) { return nil, true }}
			sut := tx.NewPostgresReadManager(lost.start(t), slog.New(slog.DiscardHandler))

			got, err := sut.Read(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, func(context.Context) (int, error) { return 7, nil })

			require.ErrorIs(t, err, errors.ErrUnavailable)
			require.NotErrorIs(t, err, errors.ErrOutcomeUnknown)
			assert.Zero(t, got)
		})
	}
}

// rejection は、処理が拒否を返した時の、コミットの答えと、返すものである。
type rejection struct {
	id          string
	name        string
	description string
	isolation   tx.Isolation
	answer      func(commit int) ([]pgproto3.BackendMessage, bool)
	wantCalls   int
	wantRefusal bool
	wantErr     error
	wantLog     bool
}

var errRefusal = errors.Define(errors.ErrPrecondition, "loan_limit", "貸出上限に達している")

func checkRejections(t *testing.T, tests []rejection) {
	t.Helper()
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			calls := 0
			var logged bytes.Buffer
			sut := tx.NewPostgresManager(server{answer: tt.answer}.start(t), slog.New(slog.NewTextHandler(&logged, nil)))

			_, err := sut.Run(t.Context(), tx.Options{Isolation: tt.isolation}, func(context.Context) (int, error) {
				calls++
				return 7, errRefusal
			})

			require.ErrorIs(t, err, tt.wantErr)
			require.NotErrorIs(t, err, errors.ErrOutcomeUnknown)
			assert.Equal(t, tt.wantRefusal, errors.Is(err, errRefusal))
			assert.Equal(t, tt.wantCalls, calls)
			assert.Equal(t, tt.wantLog, strings.Contains(logged.String(), "reason=loan_limit"))
		})
	}
}

func TestManagerRunRejected(t *testing.T) {
	t.Parallel()
	checkRejections(t, []rejection{
		{
			id:   "a41c17",
			name: "READ COMMITTED なら、コミットで確かめずに、拒否を返す",
			description: `Given: READ COMMITTED で、処理が拒否を返す
When: コミットを送ると接続が切れる
Then: コミットを送らずに取り消し、その拒否が返る`,
			isolation: tx.ReadCommitted,
			answer:    func(int) ([]pgproto3.BackendMessage, bool) { return nil, true },
			wantCalls: 1, wantRefusal: true, wantErr: errRefusal, wantLog: false,
		},
	})
}

// TestManagerRunSimpleProtocol は、一度に何文も送れる設定の pool では、始めずに拒むことを確かめる。
func TestManagerRunSimpleProtocol(t *testing.T) {
	t.Parallel()
	pool, err := pgxpool.New(t.Context(), "postgres://u@127.0.0.1:1/db?default_query_exec_mode=simple_protocol")
	require.NoError(t, err)
	defer pool.Close()

	fn := func(context.Context) (int, error) { return 7, nil }

	_, runErr := tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler)).Run(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, fn)
	_, readErr := tx.NewPostgresReadManager(pool, slog.New(slog.DiscardHandler)).Read(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, fn)

	require.ErrorIs(t, runErr, tx.ErrControl)
	assert.ErrorIs(t, readErr, tx.ErrControl)
}

func TestManagerRunMisused(t *testing.T) {
	t.Parallel()
	opts := tx.Options{Isolation: tx.ReadCommitted}
	tests := []struct {
		id          string
		name        string
		description string
		call        func(ctx context.Context, m *tx.Manager, r *tx.ReadManager, inner func(context.Context) (int, error)) (int, error)
		wantErr     error
	}{
		{
			id:   "a41c0f",
			name: "Run の中で Run を呼んだら、内側の処理を呼ばずに拒む",
			description: `Given: Run の処理の中にいる
When: 同じ ctx で Run を呼ぶ
Then: 入れ子として拒む
  And: 内側の処理は呼ばれない`,
			call: func(ctx context.Context, m *tx.Manager, _ *tx.ReadManager, inner func(context.Context) (int, error)) (int, error) {
				return m.Run(ctx, opts, func(ctx context.Context) (int, error) { return m.Run(ctx, opts, inner) })
			},
			wantErr: tx.ErrNested,
		},
		{
			id:   "a41c12",
			name: "Run の中で Read を呼んだら、内側の処理を呼ばずに拒む",
			description: `Given: Run の処理の中にいる
When: 同じ ctx で Read を呼ぶ
Then: 入れ子として拒む
  And: 内側の処理は呼ばれない`,
			call: func(ctx context.Context, m *tx.Manager, r *tx.ReadManager, inner func(context.Context) (int, error)) (int, error) {
				return m.Run(ctx, opts, func(ctx context.Context) (int, error) { return r.Read(ctx, opts, inner) })
			},
			wantErr: tx.ErrNested,
		},
		{
			id:   "a41c13",
			name: "分離レベルを書き忘れたら、始めずに拒む",
			description: `Given: 分離レベルを書いていない指定
When: Run を呼ぶ
Then: 分離レベルが無いとして拒む
  And: 処理は呼ばれない`,
			call: func(ctx context.Context, m *tx.Manager, _ *tx.ReadManager, inner func(context.Context) (int, error)) (int, error) {
				return m.Run(ctx, tx.Options{}, inner) //nolint:exhaustruct // 書き忘れを起こす
			},
			wantErr: tx.ErrNoIsolation,
		},
		{
			id:   "a41c1a",
			name: "Read でも、分離レベルを書き忘れたら、始めずに拒む",
			description: `Given: 分離レベルを書いていない指定
When: Read を呼ぶ
Then: 分離レベルが無いとして拒む
  And: 処理は呼ばれない`,
			call: func(ctx context.Context, _ *tx.Manager, r *tx.ReadManager, inner func(context.Context) (int, error)) (int, error) {
				return r.Read(ctx, tx.Options{}, inner) //nolint:exhaustruct // 書き忘れを起こす
			},
			wantErr: tx.ErrNoIsolation,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			pool := server{answer: func(int) ([]pgproto3.BackendMessage, bool) { return done("COMMIT", 'I'), false }}.start(t)
			logger := slog.New(slog.DiscardHandler)
			ctx, cancel := context.WithTimeout(t.Context(), 5*time.Second) // 拒まなければ、一つしかない接続を自分で待ち続ける
			defer cancel()
			calls := 0

			_, err := tt.call(ctx, tx.NewPostgresManager(pool, logger), tx.NewPostgresReadManager(pool, logger), func(context.Context) (int, error) {
				calls++
				return 7, nil
			})

			require.ErrorIs(t, err, tt.wantErr)
			assert.Zero(t, calls)
		})
	}
}
