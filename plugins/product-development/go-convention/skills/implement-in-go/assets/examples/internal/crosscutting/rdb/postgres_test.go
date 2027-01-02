package rdb_test

import (
	"context"
	"crypto/tls"
	"fmt"
	"io"
	"net"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgproto3"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
)

var errTaken = errors.Define(errors.ErrPrecondition, "taken", "すでに使われている")

// TestTranslateSQLState は、サーバーが SQLSTATE で答えた失敗の種類を確かめる。
func TestTranslateSQLState(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		states                []string
		want                  string // 種類と理由コード
	}{
		{
			id: "7c1e01", name: "同時更新の競合",
			description: `Given: 直列化の失敗、デッドロック、ロックを取れない
When: 翻訳する
Then: 同時更新で競合した`,
			states: []string{"40001", "40P01", "55P03"}, want: "conflict/conflict",
		},
		{
			id: "7c1e02", name: "接続の例外、サーバーの停止、結果の不明、資源の不足",
			description: `Given: 待てば回復しうる失敗
When: 翻訳する
Then: いまは利用できない`,
			states: []string{"08000", "08001", "08003", "08006", "08007", "40003", "57P01", "57P02", "57P03", "57P05", "53000", "53100", "53200", "53300", "53400"}, want: "unavailable/unavailable",
		},
		{
			id: "7c1e03", name: "待っても直らない、設定と保存先の誤り",
			description: `Given: 接続の拒否、DB の削除、権限や表の不足、認証の失敗、破損
When: 翻訳する
Then: 内部エラー`,
			states: []string{"08004", "3D000", "42501", "42P01", "57P04", "28000", "28P01", "58000", "58030", "XX000", "XX001"}, want: "internal/internal",
		},
		{
			id: "7c1e04", name: "表に無い SQLSTATE",
			description: `Given: 実装の誤りか、知らない失敗
When: 翻訳する
Then: 種類を付けず、分類できない内部エラーになる`,
			states: []string{"08P01", "22012", "23502", "23505", "25006", "42703", "57014", "99999"}, want: "internal/unclassified",
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			for _, state := range tt.states {
				cause := &pgconn.PgError{Code: state}

				got := rdb.Translate(t.Context(), cause, nil)

				assert.Equal(t, tt.want, kind(got), state)
				assert.NotErrorIs(t, got, errors.ErrOutcomeUnknown, state)
				assert.Equal(t, state, rdb.SQLState(got), "元のエラーをたどれる")
			}
		})
	}
}

func kind(err error) string {
	reason := errors.Reasons(err)[0]
	return reason.Kind().Name() + "/" + reason.Reason()
}

// serve は、接続を一つずつ answer に渡すサーバーを始め、そこへの接続の設定を返す。
func serve(t *testing.T, answer func(net.Conn)) *pgconn.Config {
	t.Helper()
	listener, err := (&net.ListenConfig{}).Listen(t.Context(), "tcp", "127.0.0.1:0")
	require.NoError(t, err)
	done := make(chan struct{})
	go func() {
		defer close(done)
		for {
			conn, err := listener.Accept()
			if err != nil {
				return
			}
			answer(conn)
			_ = conn.Close() //nolint:errcheck // 相手が先に閉じることがある
		}
	}()
	t.Cleanup(func() {
		_ = listener.Close() //nolint:errcheck // 待ち受けをやめた後のこともある
		<-done
	})
	config, err := pgconn.ParseConfig(fmt.Sprintf("postgres://u@%s/db?sslmode=disable", listener.Addr()))
	require.NoError(t, err)
	return config
}

// accept は、始まりの要求を読み、messages を返す。
func accept(conn net.Conn, messages ...pgproto3.BackendMessage) bool {
	backend := pgproto3.NewBackend(conn, conn)
	if _, err := backend.ReceiveStartupMessage(); err != nil {
		return false
	}
	for _, message := range messages {
		backend.Send(message)
	}
	return backend.Flush() == nil
}

func connectOnly(t *testing.T, config *pgconn.Config) error {
	t.Helper()
	_, err := pgconn.ConnectConfig(t.Context(), config)
	return err
}

// queryAfter は、接続した後に一つの文を送り、その失敗を返す。
func queryAfter(t *testing.T, answer func(net.Conn)) error {
	t.Helper()
	config := serve(t, func(conn net.Conn) {
		if accept(conn, &pgproto3.AuthenticationOk{}, &pgproto3.ReadyForQuery{TxStatus: 'I'}) {
			answer(conn)
		}
	})
	conn, err := pgconn.ConnectConfig(t.Context(), config)
	require.NoError(t, err)
	t.Cleanup(func() { _ = conn.Close(context.Background()) }) //nolint:errcheck // すでに切れている
	return conn.Exec(t.Context(), "select 1").Close()
}

// TestTranslateConnection は、サーバーの答えを待つ間と、接続の前後で起きた失敗の種類を確かめる。
func TestTranslateConnection(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		fail                  func(t *testing.T) error
		want                  string
	}{
		{
			id: "7c1e11", name: "待ち受けていない相手",
			description: `Given: だれも待ち受けていない
When: 接続する
Then: いまは利用できない`,
			fail: func(t *testing.T) error {
				t.Helper()
				config := serve(t, func(net.Conn) {})
				config.DialFunc = func(ctx context.Context, network, _ string) (net.Conn, error) {
					return (&net.Dialer{}).DialContext(ctx, network, "127.0.0.1:1") // 特権の要る番号なので、テストの間に使われない
				}
				return connectOnly(t, config)
			},
			want: "unavailable/unavailable",
		},
		{
			id: "7c1e12", name: "答えない相手への接続の期限切れ",
			description: `Given: 接続は受けるが、何も答えない
When: 接続の期限が切れる
Then: 時間切れ`,
			fail: func(t *testing.T) error {
				t.Helper()
				config := serve(t, func(conn net.Conn) { _, _ = io.Copy(io.Discard, conn) }) //nolint:errcheck // 相手が諦めるまで待つ
				config.ConnectTimeout = 100 * time.Millisecond
				return connectOnly(t, config)
			},
			want: "timeout/timeout",
		},
		{
			id: "7c1e13", name: "接続の途中で、パスワードを断られた",
			description: `Given: サーバーが認証の失敗（28P01）を答える
When: 接続する
Then: 接続の確立の失敗でも、内部エラー`,
			fail: func(t *testing.T) error {
				t.Helper()
				return connectOnly(t, serve(t, func(conn net.Conn) {
					accept(conn, &pgproto3.ErrorResponse{Severity: "FATAL", SeverityUnlocalized: "FATAL", Code: "28P01"})
				}))
			},
			want: "internal/internal",
		},
		{
			id: "7c1e18", name: "接続の途中で、TLS を断られた",
			description: `Given: サーバーが TLS を受け付けない
When: TLS で接続する
Then: 接続の確立の失敗として、いまは利用できない`,
			fail: func(t *testing.T) error {
				t.Helper()
				config := serve(t, func(conn net.Conn) {
					if _, err := pgproto3.NewBackend(conn, conn).ReceiveStartupMessage(); err == nil {
						_, _ = conn.Write([]byte("N")) //nolint:errcheck // 届かなければ、切断として返る
					}
				})
				config.TLSConfig = &tls.Config{ServerName: "db.example", MinVersion: tls.VersionTLS13}
				return connectOnly(t, config)
			},
			want: "unavailable/unavailable",
		},
		{
			id: "7c1e19", name: "接続の途中で、表に無い理由を答えられた",
			description: `Given: サーバーがプロトコルの違反（08P01）を答える
When: 接続する
Then: 接続の確立の失敗でも、種類を推測しない`,
			fail: func(t *testing.T) error {
				t.Helper()
				return connectOnly(t, serve(t, func(conn net.Conn) {
					accept(conn, &pgproto3.ErrorResponse{Severity: "FATAL", SeverityUnlocalized: "FATAL", Code: "08P01"})
				}))
			},
			want: "internal/unclassified",
		},
		{
			id: "7c1e14", name: "文を送った後の切断",
			description: `Given: 接続できた
When: 文の答えを返さずに、サーバーが閉じる
Then: いまは利用できない`,
			fail: func(t *testing.T) error {
				t.Helper()
				return queryAfter(t, func(conn net.Conn) { _, _ = conn.Read(make([]byte, 1024)) }) //nolint:errcheck // 読んだ後に閉じる
			},
			want: "unavailable/unavailable",
		},
		{
			id: "7c1e15", name: "文を送った後のリセット",
			description: `Given: 接続できた
When: 文の答えを返さずに、相手が接続をリセットする
Then: いまは利用できない`,
			fail: func(t *testing.T) error {
				t.Helper()
				return queryAfter(t, func(conn net.Conn) {
					_, _ = conn.Read(make([]byte, 1024)) //nolint:errcheck // 読んだ後にリセットする
					if tcp, ok := conn.(*net.TCPConn); ok {
						_ = tcp.SetLinger(0) //nolint:errcheck // 失敗すれば、切断として返る
					}
				})
			},
			want: "unavailable/unavailable",
		},
		{
			id: "7c1e16", name: "閉じた接続",
			description: `Given: 閉じた接続がある
When: 文を送る
Then: いまは利用できない`,
			fail: func(t *testing.T) error {
				t.Helper()
				conn, err := pgconn.ConnectConfig(t.Context(), serve(t, func(conn net.Conn) {
					accept(conn, &pgproto3.AuthenticationOk{}, &pgproto3.ReadyForQuery{TxStatus: 'I'})
				}))
				require.NoError(t, err)
				require.NoError(t, conn.Close(t.Context()))
				return conn.Exec(t.Context(), "select 1").Close()
			},
			want: "unavailable/unavailable",
		},
		{
			id: "7c1e17", name: "閉じたプール",
			description: `Given: プールを閉じた
When: 接続を借りる
Then: いまは利用できない`,
			fail: func(t *testing.T) error {
				t.Helper()
				pool, err := rdb.NewPool(t.Context(), "postgres://u@127.0.0.1:1/db?sslmode=disable")
				require.NoError(t, err)
				pool.Close()
				_, err = pool.Acquire(t.Context())
				return err
			},
			want: "unavailable/unavailable",
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			cause := tt.fail(t)
			require.Error(t, cause)

			got := rdb.Translate(t.Context(), cause, nil)

			assert.Equal(t, tt.want, kind(got), cause.Error())
		})
	}
}

// TestTranslateByCaller は、呼び出し側の ctx、制約の対応、元のエラーで決まる結果を確かめる。
func TestTranslateByCaller(t *testing.T) {
	t.Parallel()
	constraints := rdb.Constraints{"taken_key": errTaken}
	tests := []struct {
		id, name, description string
		canceled              bool
		cause, want           error
	}{
		{
			id: "7c1e21", name: "対応を決めた制約の違反は、具体エラーになる",
			description: `Given: 制約名と具体エラーの対応がある
When: その制約の違反を翻訳する
Then: 対応する具体エラー`,
			canceled: false, cause: &pgconn.PgError{Code: "23505", ConstraintName: "taken_key"}, want: errTaken,
		},
		{
			id: "7c1e22", name: "中断した後は、DB の失敗より、中断を返す",
			description: `Given: 呼び出し側が中断した
When: クエリのキャンセル（57014）を翻訳する
Then: 中断`,
			canceled: true, cause: &pgconn.PgError{Code: "57014"}, want: context.Canceled,
		},
		{
			id: "7c1e23", name: "行が無ければ、存在しない",
			description: `Given: 一行を求めた
When: 行が無いことを翻訳する
Then: 存在しない`,
			canceled: false, cause: pgx.ErrNoRows, want: errors.ErrNotFound,
		},
		{
			id: "7c1e24", name: "失敗が無ければ、nil のまま返す",
			description: `Given: 失敗が無い
When: 翻訳する
Then: nil`,
			canceled: false, cause: nil, want: nil,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			ctx, cancel := context.WithCancel(t.Context())
			defer cancel()
			if tt.canceled {
				cancel()
			}

			got := rdb.Translate(ctx, tt.cause, constraints)

			require.ErrorIs(t, got, tt.want)
		})
	}
}

// TestExecutorFromContext は、トランザクションの外で使えないことを確かめる。
func TestExecutorFromContext(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		want                  error
	}{
		{
			id: "7c1e31", name: "トランザクションが無ければ、使えない",
			description: `Given: トランザクションを始めていない ctx がある
When: Executor を求める
Then: 呼び方の間違いとして、内部エラー`,
			want: rdb.ErrNoTransaction,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()

			_, err := rdb.ExecutorFromContext(t.Context())

			require.ErrorIs(t, err, tt.want)
		})
	}
}
