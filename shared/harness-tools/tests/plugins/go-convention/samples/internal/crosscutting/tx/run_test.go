package tx_test

import (
	"context"
	"fmt"
	"log/slog"
	"net"
	"strings"
	"sync/atomic"
	"testing"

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
		switch word := strings.ToUpper(strings.Fields(query.String)[0]); word {
		case "COMMIT":
			reply, hangUp = s.answer(int(commits.Add(1)))
		case "BEGIN":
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
	return []pgproto3.BackendMessage{&pgproto3.ErrorResponse{Severity: severity, Code: code}, &pgproto3.ReadyForQuery{TxStatus: 'I'}}
}

func TestManagerRun(t *testing.T) {
	t.Parallel()
	retry := tx.Options{Isolation: tx.Serializable, RetryOn: tx.SerializationFailure, MaxRetries: 1}
	tests := []struct {
		id          string
		name        string
		description string
		answer      func(commit int) ([]pgproto3.BackendMessage, bool)
		wantCommit  bool
		wantUnknown bool
		wantCalls   int
	}{
		{
			id:   "a41c07",
			name: "コミットの応答の前に切断されたら、成否が不明でやり直さない",
			description: `Given: 直列化の失敗だけをやり直す
When: コミットを要求した後、応答の前に接続が切れる
Then: 成否が不明
  And: 処理は一度だけ呼ばれる`,
			answer:     func(int) ([]pgproto3.BackendMessage, bool) { return nil, true },
			wantCommit: false, wantUnknown: true, wantCalls: 1,
		},
		{
			id:   "a41c08",
			name: "コミットの応答がサーバーの停止なら、成否が不明",
			description: `Given: 直列化の失敗だけをやり直す
When: コミットを要求した後、サーバーの停止（57P01）が返って切れる
Then: 成否が不明`,
			answer:     func(int) ([]pgproto3.BackendMessage, bool) { return refused("FATAL", "57P01")[:1], true },
			wantCommit: false, wantUnknown: true, wantCalls: 1,
		},
		{
			id:   "a41c09",
			name: "コミットの応答が結果不明（40003）なら、成否が不明",
			description: `Given: 直列化の失敗だけをやり直す
When: コミットに 40003 が返る
Then: 成否が不明`,
			answer:     func(int) ([]pgproto3.BackendMessage, bool) { return refused("ERROR", "40003"), false },
			wantCommit: false, wantUnknown: true, wantCalls: 1,
		},
		{
			id:   "a41c0a",
			name: "コミットで直列化に失敗したら、やり直して成立する",
			description: `Given: 直列化の失敗だけをやり直す
When: 一度目のコミットに 40001 が返り、二度目は成功する
Then: 成立する
  And: 処理は二度呼ばれる`,
			answer: func(commit int) ([]pgproto3.BackendMessage, bool) {
				if commit == 1 {
					return refused("ERROR", "40001"), false
				}
				return done("COMMIT", 'I'), false
			},
			wantCommit: true, wantUnknown: false, wantCalls: 2,
		},
		{
			id:   "a41c0b",
			name: "コミットが取り消しで終わったら、失敗が確かである",
			description: `Given: 直列化の失敗だけをやり直す
When: コミットの応答が ROLLBACK である
Then: 成否が不明でない失敗`,
			answer:     func(int) ([]pgproto3.BackendMessage, bool) { return done("ROLLBACK", 'I'), false },
			wantCommit: false, wantUnknown: false, wantCalls: 1,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			calls := 0
			sut := tx.NewPostgresManager(server{answer: tt.answer}.start(t), slog.New(slog.DiscardHandler))

			got, err := sut.Run(t.Context(), retry, func(context.Context) (int, error) {
				calls++
				return 7, nil
			})

			assert.Equal(t, tt.wantCalls, calls)
			assert.Equal(t, tt.wantUnknown, errors.Is(err, errors.ErrOutcomeUnknown), err)
			if tt.wantCommit {
				require.NoError(t, err)
				assert.Equal(t, 7, got)
				return
			}
			require.Error(t, err)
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

			_, err := sut.Run(ctx, tx.Options{Isolation: tx.ReadCommitted, RetryOn: tx.NoRetry, MaxRetries: 0}, func(context.Context) (int, error) {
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
			name: "読み取りの終わりに切断されたら、依存先の不調である",
			description: `Given: 何も変えない読み取り
When: コミットの応答の前に接続が切れる
Then: 依存先が利用できない`,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			lost := server{answer: func(int) ([]pgproto3.BackendMessage, bool) { return nil, true }}
			sut := tx.NewPostgresReadManager(lost.start(t), slog.New(slog.DiscardHandler))

			got, err := sut.Read(t.Context(), tx.Options{Isolation: tx.RepeatableRead, RetryOn: tx.NoRetry, MaxRetries: 0}, func(context.Context) (int, error) { return 7, nil })

			require.ErrorIs(t, err, errors.ErrUnavailable)
			assert.Zero(t, got)
		})
	}
}
