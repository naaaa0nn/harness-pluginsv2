package tx_test

import (
	"context"
	"log/slog"
	"math"
	"sync/atomic"
	"testing"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgproto3"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
)

func reasonOf(err error) string { return errors.Reasons(err)[0].Reason() }

// rewriter は、SQL を COMMIT に書き換える。pgx は、接続もここへ渡す。
type rewriter struct{}

func (rewriter) RewriteQuery(context.Context, *pgx.Conn, string, []any) (string, []any, error) {
	return "COMMIT", nil, nil
}

// TestManagerOwnsTransaction は、処理がトランザクションを終わらせようとし、その失敗を飲み込んでも、何も確定せず、成立と答えないことを確かめる。
func TestManagerOwnsTransaction(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id          string
		name        string
		description string
		sql         []string
		args        []any
		wantReason  string
	}{
		{
			id:   "e85a01",
			name: "トランザクションを制御する文は、送る前に拒む",
			description: `Given: 行を一つ書いた
When: トランザクションを制御する文を実行し、失敗を飲み込む
Then: 書いた人の誤りとして、内部エラー
  And: 行は残らない`,
			sql: []string{
				"BEGIN", "START TRANSACTION", "COMMIT", "COMMIT AND CHAIN", "END", "ABORT", "ROLLBACK", "ROLLBACK AND CHAIN",
				"SAVEPOINT tx_manager_fn", "RELEASE SAVEPOINT tx_manager_fn", "ROLLBACK TO SAVEPOINT tx_manager_fn", "PREPARE TRANSACTION 'x'", "COMMIT PREPARED 'x'",
			},
			args: nil, wantReason: "tx_control",
		},
		{
			id:   "e85a02",
			name: "制御する文を、空白、注釈、空の文の後に置いても拒む",
			description: `Given: 行を一つ書いた
When: 空白、注釈、空の文の後に COMMIT を置いて実行し、失敗を飲み込む
Then: 書いた人の誤りとして、内部エラー
  And: 行は残らない`,
			sql: []string{
				"\n\t\v\f\r commit", ";; Commit;", "-- name: Find :one\nCOMMIT", "-- SELECT\rCOMMIT", "/* SELECT */COMMIT/**/AND CHAIN", "/***/ /*/ SELECT */ COMMIT",
				"/* a /* SELECT */ SELECT */ COMMIT", "/* /* */ SELECT */ COMMIT", "-- SELECT 1\n/* /* */ */ COMMIT",
			},
			args: nil, wantReason: "tx_control",
		},
		{
			id:   "e85a03",
			name: "文を並べて、二つ目で終わらせることはできない",
			description: `Given: 行を一つ書いた
When: 引数の無い一つの文字列に、SELECT と COMMIT を並べて実行し、失敗を飲み込む
Then: PostgreSQL が拒み、内部エラー
  And: 行は残らない`,
			sql:  []string{"SELECT 1; COMMIT", "SELECT 1; COMMIT AND CHAIN; SELECT 1", "SELECT 1; COMMIT; BEGIN; SAVEPOINT tx_manager_fn"},
			args: nil, wantReason: "tx_rolled_back",
		},
		{
			id:   "e85a04",
			name: "手続きと無名の処理の中からも、終わらせることも、レベルを変えることもできない",
			description: `Given: 行を一つ書いた
When: DO か CALL の中の COMMIT、設定の関数、SET で変えようとし、失敗を飲み込む
Then: PostgreSQL が拒み、内部エラー
  And: 行は残らない`,
			sql: []string{
				"DO $$ BEGIN COMMIT; END $$", "DO $$ BEGIN ROLLBACK; END $$", "CALL owner_commit()", "SELECT owner_commit_f()",
				"SELECT set_config('transaction_isolation', 'read committed', true)", "SET LOCAL transaction_isolation = 'read committed'",
				"SET TRANSACTION ISOLATION LEVEL READ COMMITTED", "DO $$ BEGIN SET TRANSACTION ISOLATION LEVEL READ COMMITTED; END $$",
			},
			args: nil, wantReason: "tx_rolled_back",
		},
		{
			id:   "e85a05",
			name: "単純プロトコルへ替える引数は拒む",
			description: `Given: 行を一つ書いた
When: 単純プロトコルを指定し、SELECT と COMMIT を並べて実行し、失敗を飲み込む
Then: 書いた人の誤りとして、内部エラー
  And: 行は残らない`,
			sql: []string{"SELECT 1; COMMIT"}, args: []any{pgx.QueryExecModeSimpleProtocol}, wantReason: "tx_control",
		},
		{
			id:   "e85a06",
			name: "SQL を書き換える引数は拒む",
			description: `Given: 行を一つ書いた
When: SQL を COMMIT に書き換える引数を渡し、失敗を飲み込む
Then: 書いた人の誤りとして、内部エラー
  And: 行は残らない`,
			sql: []string{"SELECT 1"}, args: []any{rewriter{}}, wantReason: "tx_control",
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			b := newBalances(t, db, "owner_"+tt.id)
			_, err := b.pool.Exec(t.Context(), `CREATE OR REPLACE PROCEDURE owner_commit() LANGUAGE plpgsql AS 'BEGIN COMMIT; END';
				CREATE OR REPLACE FUNCTION owner_commit_f() RETURNS int LANGUAGE plpgsql AS 'BEGIN COMMIT; RETURN 1; END'`)
			require.NoError(t, err)
			calls := map[string]func(ctx context.Context, e rdb.Executor, sql string) error{
				"Exec": func(ctx context.Context, e rdb.Executor, sql string) error {
					_, err := e.Exec(ctx, sql, tt.args...)
					return err
				},
				"Query": func(ctx context.Context, e rdb.Executor, sql string) error {
					rows, err := e.Query(ctx, sql, tt.args...)
					if err != nil {
						return err
					}
					rows.Close()
					return rows.Err()
				},
				"QueryRow": func(ctx context.Context, e rdb.Executor, sql string) error {
					var n int
					return e.QueryRow(ctx, sql, tt.args...).Scan(&n)
				},
			}
			for _, sql := range tt.sql {
				for name, call := range calls {
					b.reset(t)
					_, err := b.manager.Run(t.Context(), tx.Options{Isolation: tx.RepeatableRead}, func(ctx context.Context) (int, error) {
						executor, err := rdb.ExecutorFromContext(ctx)
						if err != nil {
							return 0, err
						}
						if err := execute(ctx, "INSERT INTO "+b.table+" VALUES (3, 0)"); err != nil {
							return 0, err
						}
						assert.Error(t, call(ctx, executor, sql), "%s %q", name, sql)
						return 7, nil
					})
					assert.Equal(t, tt.wantReason, reasonOf(err), "%s %q: %v", name, sql, err)
					assert.NotErrorIs(t, err, errors.ErrOutcomeUnknown, "%s %q", name, sql)
					assert.Equal(t, 2, b.stored(t, "SELECT count(*)"), "%s %q", name, sql)
				}
			}
		})
	}
}

// TestExecutorAccepts は、普段の書き方を拒まないことを確かめる。
func TestExecutorAccepts(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id          string
		name        string
		description string
		sql         string
		args        []any
	}{
		{id: "e85a07", name: "注釈の後の SELECT と、文の中の commit", description: "Given: Run の処理の中にいる\nWhen: 注釈の後に SELECT を置き、値に commit を含める\nThen: 読める", sql: "-- name: Commit :one\n/* BEGIN */ SELECT length('commit') + $1::int - 5", args: []any{0}},
		{id: "e85a14", name: "先頭と、END の前に注釈のある SELECT", description: "Given: Run の処理の中にいる\nWhen: 先頭と、CASE を閉じる END の前に注釈を置いて SELECT を実行する\nThen: 読める", sql: "/* 集計 */ SELECT CASE WHEN true THEN 1 ELSE 0 /* 既定値 */ END", args: nil},
		{id: "e85a08", name: "括弧で始まる SELECT", description: "Given: Run の処理の中にいる\nWhen: 括弧で始まる SELECT を実行する\nThen: 読める", sql: "(SELECT 1)", args: nil},
		{id: "e85a09", name: "名前付きの引数", description: "Given: Run の処理の中にいる\nWhen: NamedArgs で値を渡す\nThen: 読める", sql: "SELECT @n::int", args: []any{pgx.NamedArgs{"n": 1}}},
		{id: "e85a0a", name: "過不足を許さない名前付きの引数", description: "Given: Run の処理の中にいる\nWhen: StrictNamedArgs で値を渡す\nThen: 読める", sql: "SELECT @n::int", args: []any{pgx.StrictNamedArgs{"n": 1}}},
		{id: "e85a0b", name: "拡張プロトコルのままの指定", description: "Given: Run の処理の中にいる\nWhen: 拡張プロトコルの中で、実行の仕方を指定する\nThen: 読める", sql: "SELECT $1::int", args: []any{pgx.QueryExecModeDescribeExec, 1}},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			b := newBalances(t, db, "owner_"+tt.id)

			got, err := b.manager.Run(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (int, error) {
				executor, err := rdb.ExecutorFromContext(ctx)
				if err != nil {
					return 0, err
				}
				var n int
				if err := executor.QueryRow(ctx, tt.sql, tt.args...).Scan(&n); err != nil {
					return 0, err
				}
				tag, err := executor.Exec(ctx, tt.sql, tt.args...)
				assert.Equal(t, int64(1), tag.RowsAffected())
				return n, err
			})

			require.NoError(t, err)
			assert.Equal(t, 1, got)
		})
	}
}

// TestExecutorExpires は、処理が終わった後に、持ち出した Executor が使えないことを、一つしかない接続で確かめる。
func TestExecutorExpires(t *testing.T) {
	t.Parallel()
	refusal := errors.Define(errors.ErrPrecondition, "refused", "断る")
	tests := []struct {
		id          string
		name        string
		description string
		finish      func(ctx context.Context, attempt int) error
	}{
		{
			id: "e85a0c", name: "成立した後",
			description: "Given: 処理の中で取り出した Executor を持ち出した\nWhen: 成立した後と、次の Run の中で使う\nThen: 送る前に拒む",
			finish:      func(context.Context, int) error { return nil },
		},
		{
			id: "e85a0d", name: "拒否した後",
			description: "Given: 処理の中で取り出した Executor を持ち出した\nWhen: 拒否を返した後と、次の Run の中で使う\nThen: 送る前に拒む",
			finish:      func(context.Context, int) error { return refusal },
		},
		{
			id: "e85a0e", name: "panic した後",
			description: "Given: 処理の中で取り出した Executor を持ち出した\nWhen: panic した後と、次の Run の中で使う\nThen: 送る前に拒む",
			finish:      func(context.Context, int) error { panic("処理の中の panic") },
		},
		{
			id: "e85a0f", name: "やり直した時の、前の試行",
			description: "Given: 一度目の試行で取り出した Executor を持ち出した\nWhen: 二度目の試行の後と、次の Run の中で使う\nThen: 送る前に拒む",
			finish: func(ctx context.Context, attempt int) error {
				if attempt == 1 {
					return execute(ctx, "DO $$ BEGIN RAISE EXCEPTION 'x' USING ERRCODE = '40001'; END $$")
				}
				return nil
			},
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			table := "expire_" + tt.id
			pool := connect(t, db, 1)
			defer integrationtest.ClosePool(t, pool)
			_, err := pool.Exec(t.Context(), "DROP TABLE IF EXISTS "+table+"; CREATE TABLE "+table+" (n int)")
			require.NoError(t, err)
			sut := tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler))
			opts := tx.Options{Isolation: tx.ReadCommitted}
			var kept rdb.Executor
			attempt := 0
			func() {
				defer func() { _ = recover() }()                                           //nolint:errcheck // panic した後を確かめる
				_, _ = sut.Run(t.Context(), opts, func(ctx context.Context) (int, error) { //nolint:errcheck // 終わった後を確かめる
					attempt++
					executor, err := rdb.ExecutorFromContext(ctx)
					if attempt == 1 {
						kept = executor
					}
					if err != nil {
						return 0, err
					}
					return 0, tt.finish(ctx, attempt)
				})
			}()
			use := func() {
				_, err := kept.Exec(t.Context(), "INSERT INTO "+table+" VALUES (1)")
				assert.Equal(t, "tx_finished", reasonOf(err), "%v", err)
			}

			use()
			_, err = sut.Run(t.Context(), opts, func(context.Context) (int, error) {
				use()
				return 0, nil
			})

			require.NoError(t, err)
			var rows int
			require.NoError(t, pool.QueryRow(t.Context(), "SELECT count(*) FROM "+table).Scan(&rows))
			assert.Zero(t, rows)
		})
	}
}

// TestManagerRunOpenRows は、結果を閉じずに返ったら、COMMIT を送らず、成否不明とも言わないことを確かめる。
func TestManagerRunOpenRows(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id          string
		name        string
		description string
		isolation   tx.Isolation
		result      error
	}{
		{
			id: "e85a10", name: "成功を返した時", isolation: tx.ReadCommitted, result: nil,
			description: "Given: 行を一つ書き、二行のうち一行だけを読んだ\nWhen: 結果を閉じずに、成功を返す\nThen: 書いた人の誤りとして、内部エラー\n  And: 行は残らず、次の Run が動く",
		},
		{
			id: "e85a11", name: "拒否を返した時", isolation: tx.RepeatableRead, result: errors.ErrPrecondition,
			description: "Given: 行を一つ書き、二行のうち一行だけを読んだ\nWhen: 結果を閉じずに、拒否を返す\nThen: 書いた人の誤りとして、内部エラー\n  And: 行は残らず、次の Run が動く",
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			b := newBalances(t, db, "owner_"+tt.id)

			_, err := b.manager.Run(t.Context(), tx.Options{Isolation: tt.isolation}, func(ctx context.Context) (int, error) {
				if err := execute(ctx, "INSERT INTO "+b.table+" VALUES (3, 0)"); err != nil {
					return 0, err
				}
				executor, err := rdb.ExecutorFromContext(ctx)
				if err != nil {
					return 0, err
				}
				rows, err := executor.Query(ctx, "SELECT n FROM "+b.table) //nolint:rowserrcheck // 閉じ忘れを起こす
				if err != nil {
					return 0, err
				}
				rows.Next()
				return 7, tt.result
			})

			assert.Equal(t, "tx_result_open", reasonOf(err), "%v", err)
			require.NotErrorIs(t, err, errors.ErrOutcomeUnknown)
			assert.Equal(t, 2, b.stored(t, "SELECT count(*)"))
			b.run(t, tt.isolation, func(ctx context.Context) error { return execute(ctx, "SELECT 1") })
		})
	}
}

// TestManagerRunBeforeCommit は、COMMIT を送る前に決まった失敗を、fn の返し方に左右されずに伝えることを確かめる。
func TestManagerRunBeforeCommit(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id          string
		name        string
		description string
		fn          func(ctx context.Context, b balances) error
		wantErr     error
		wantUnknown bool
	}{
		{
			id: "e85a12", name: "処理の中で接続が切れたのを飲み込んでも、成立しなかったと言える",
			description: "Given: 処理が使う接続を特定した\nWhen: 別の接続が処理の接続を切り、処理はその失敗を飲み込む\nThen: 書いた人の誤りとして、内部エラー\n  And: 成否が不明ではない",
			fn: func(ctx context.Context, b balances) error {
				pid, err := query(ctx, "SELECT pg_backend_pid()")
				if err != nil {
					return err
				}
				var stopped bool
				err = b.pool.QueryRow(ctx, "SELECT pg_terminate_backend($1, 5000)", pid).Scan(&stopped)
				if err != nil {
					return err
				}
				assert.True(t, stopped)
				assert.Error(t, execute(ctx, "SELECT 1"))
				return nil
			},
			wantErr: tx.ErrRolledBack, wantUnknown: false,
		},
		{
			id: "e85a13", name: "取り消された試行でも、成否不明の印を失わず、やり直さない",
			description: "Given: DB が 40001 で試行を取り消した\nWhen: 処理が、成否不明の印の付いた error を返す\nThen: 印の付いた元の error が返る",
			fn: func(ctx context.Context, _ balances) error {
				assert.Error(t, execute(ctx, "DO $$ BEGIN RAISE EXCEPTION 'x' USING ERRCODE = '40001'; END $$"))
				return errors.OutcomeUnknown(errors.ErrUnavailable)
			},
			wantErr: errors.ErrUnavailable, wantUnknown: true,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			b := newBalances(t, db, "owner_"+tt.id)
			calls := 0

			_, err := b.manager.Run(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (int, error) {
				calls++
				return 7, tt.fn(ctx, b)
			})

			require.ErrorIs(t, err, tt.wantErr)
			assert.Equal(t, tt.wantUnknown, errors.Is(err, errors.ErrOutcomeUnknown))
			assert.Equal(t, 1, calls)
		})
	}
}

// TestExecutorRecognizesControl は、制御する文だけを送る前に拒むことを、DB なしで確かめる。
// 拒まない文は、SQL に答えない代わりのサーバーへ届き、別の失敗になる。
func TestExecutorRecognizesControl(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id          string
		name        string
		description string
		sql         []string
		want        bool
	}{
		{
			id: "e85a15", name: "注釈を飛ばした最初の語が制御する文なら、拒む", want: true,
			description: "Given: Run の処理の中にいる\nWhen: 空白、空の文、入れ子の注釈の後に、制御する文を置く\nThen: 送る前に拒む",
			sql: []string{
				"COMMIT", "end", "Abort;", "commit/**/and chain", "\n\t\v\f\r ;; commit", "-- SELECT\rCOMMIT", "--\n--\nROLLBACK",
				"/* a /* b */ SELECT */ COMMIT", "/***/ /*/ SELECT */ COMMIT", "/* /* */ */-- x\nSAVEPOINT s", "PREPARE TRANSACTION 'x'", "prepare /* a */ -- b\n transaction 'x'",
			},
		},
		{
			id: "e85a16", name: "制御する語が、最初の語でなければ、拒まない", want: false,
			description: "Given: Run の処理の中にいる\nWhen: 注釈、値、文の途中に、制御する語を置く\nThen: 送る",
			sql: []string{
				"/* 集計 */ SELECT CASE WHEN true THEN 1 ELSE 0 /* 既定値 */ END", "/* 説明 */ SELECT '*/ commit'", "-- name: Commit :one\n/* BEGIN */ SELECT 1 -- 有り\nEND",
				"/* a /* b */ COMMIT */ SELECT 1", "/* COMMIT", "-- COMMIT", "", "(SELECT 1)", "WITH begin AS (SELECT 1) SELECT 1", "PREPARE p AS SELECT 1", "PREPARE", "committed",
			},
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			for _, sql := range tt.sql {
				pool := server{answer: func(int) ([]pgproto3.BackendMessage, bool) { return nil, true }}.start(t)

				_, err := tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler)).Run(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (int, error) {
					return 0, execute(ctx, sql)
				})

				require.Error(t, err, "%q", sql)
				assert.Equal(t, tt.want, errors.Is(err, tx.ErrControl), "%q: %v", sql, err)
			}
		})
	}
}

// TestManagerRunSwallowed は、一行を書いた後の SQL の失敗が、DB に届く前のものでも、飲み込めば何も確定しないことを確かめる。
func TestManagerRunSwallowed(t *testing.T) {
	t.Parallel()
	refusal := errors.Define(errors.ErrPrecondition, "refused", "断る")
	missing := func(ctx context.Context, e rdb.Executor, _ string) error {
		_, err := e.Exec(ctx, "SELECT $1::int")
		return err
	}
	tests := []struct {
		id          string
		name        string
		description string
		fail        func(ctx context.Context, e rdb.Executor, table string) error
		wantFailure error // fail が返すはずの失敗。nil なら、失敗したことだけを見る
		result      error
		wantErr     error
		wantRows    int
	}{
		{
			id: "e85a17", name: "引数の数の誤り", fail: missing, wantFailure: nil, result: nil, wantErr: tx.ErrRolledBack, wantRows: 2,
			description: "Given: 行を一つ書いた\nWhen: 引数の足りない SQL の失敗を飲み込み、成功を返す\nThen: 書いた人の誤りとして、内部エラー\n  And: 行は残らない",
		},
		{
			id: "e85a18", name: "引数の型の変換の失敗", wantFailure: nil, result: nil, wantErr: tx.ErrRolledBack, wantRows: 2,
			description: "Given: 行を一つ書いた\nWhen: 四バイトの整数の引数に、収まらない値を渡した SQL の失敗を飲み込み、成功を返す\nThen: 書いた人の誤りとして、内部エラー\n  And: 行は残らない",
			fail: func(ctx context.Context, e rdb.Executor, _ string) error {
				_, err := e.Exec(ctx, "SELECT $1::int", int64(math.MaxInt64))
				return err
			},
		},
		{
			id: "e85a19", name: "前の結果を読み終える前の SQL", wantFailure: nil, result: nil, wantErr: tx.ErrRolledBack, wantRows: 2,
			description: "Given: 行を一つ書き、結果を読んでいる途中である\nWhen: 次の SQL の失敗を飲み込み、結果を閉じて、成功を返す\nThen: 書いた人の誤りとして、内部エラー\n  And: 行は残らない",
			fail: func(ctx context.Context, e rdb.Executor, table string) error {
				rows, err := e.Query(ctx, "SELECT n FROM "+table) //nolint:rowserrcheck // 次の SQL の失敗を起こす
				if err != nil {
					return nil // 起こす失敗と違うので、下の確かめで落とす
				}
				defer rows.Close()
				_, err = e.Exec(ctx, "SELECT 1")
				return err
			},
		},
		{
			id: "e85a1a", name: "読んだ値の変換の失敗", wantFailure: nil, result: nil, wantErr: tx.ErrRolledBack, wantRows: 2,
			description: "Given: 行を一つ書いた\nWhen: NULL を整数へ読む失敗を飲み込み、成功を返す\nThen: 書いた人の誤りとして、内部エラー\n  And: 行は残らない",
			fail: func(ctx context.Context, e rdb.Executor, _ string) error {
				var n int
				return e.QueryRow(ctx, "SELECT NULL::int").Scan(&n)
			},
		},
		{
			id: "e85a1d", name: "Query の結果の Scan の失敗", wantFailure: nil, result: nil, wantErr: tx.ErrRolledBack, wantRows: 2,
			description: "Given: 行を一つ書いた\nWhen: 文字を整数へ読む Scan の失敗を飲み込み、結果に何も呼ばずに、成功を返す\nThen: 書いた人の誤りとして、内部エラー\n  And: 行は残らない",
			fail: func(ctx context.Context, e rdb.Executor, _ string) error {
				rows, err := e.Query(ctx, "SELECT 'x'::text") //nolint:rowserrcheck // 見ない誤りを起こす
				if err != nil {
					return nil // 起こす失敗と違うので、下の確かめで落とす
				}
				rows.Next()
				return rows.Scan(new(int))
			},
		},
		{
			id: "e85a1e", name: "Query の結果の Values の失敗", wantFailure: nil, result: nil, wantErr: tx.ErrRolledBack, wantRows: 2,
			description: "Given: 行を一つ書いた\nWhen: 収まらない数の JSON を読む Values の失敗を飲み込み、結果に何も呼ばずに、成功を返す\nThen: 書いた人の誤りとして、内部エラー\n  And: 行は残らない",
			fail: func(ctx context.Context, e rdb.Executor, _ string) error {
				rows, err := e.Query(ctx, "SELECT '1e999'::json") //nolint:rowserrcheck // 見ない誤りを起こす
				if err != nil {
					return nil // 起こす失敗と違うので、下の確かめで落とす
				}
				rows.Next()
				_, err = rows.Values()
				return err
			},
		},
		{
			id: "e85a1b", name: "失敗を別の error に替えた時", fail: missing, wantFailure: nil, result: refusal, wantErr: refusal, wantRows: 2,
			description: "Given: 行を一つ書いた\nWhen: 引数の足りない SQL の失敗を、拒否に替えて返す\nThen: その拒否が返る\n  And: 行は残らない",
		},
		{
			id: "e85a1c", name: "行が無いことは、失敗に数えない", wantFailure: pgx.ErrNoRows, result: nil, wantErr: nil, wantRows: 3,
			description: "Given: 行を一つ書いた\nWhen: 一行を求めた SQL に行が無いので、作ったまま成功を返す\nThen: 成立する\n  And: 行が残る",
			fail: func(ctx context.Context, e rdb.Executor, table string) error {
				return e.QueryRow(ctx, "SELECT n FROM "+table+" WHERE id = 9").Scan(new(int))
			},
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			b := newBalances(t, db, "owner_"+tt.id)

			_, err := b.manager.Run(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (int, error) {
				executor, err := rdb.ExecutorFromContext(ctx)
				if err != nil {
					return 0, err
				}
				if err := execute(ctx, "INSERT INTO "+b.table+" VALUES (3, 0)"); err != nil {
					return 0, err
				}
				failure := tt.fail(ctx, executor, b.table)
				require.Error(t, failure)
				if tt.wantFailure != nil {
					require.ErrorIs(t, failure, tt.wantFailure)
				} else {
					assert.Error(t, execute(ctx, "SELECT 1"), "失敗の後の SQL は送らない")
				}
				return 7, tt.result
			})

			assert.ErrorIs(t, err, tt.wantErr)
			assert.Equal(t, tt.wantRows, b.stored(t, "SELECT count(*)"))
		})
	}
}

// TestManagerRunParseDeadlock は、解析中の 40P01 の伝え方によらず、初めから再試行することを確かめる。
func TestManagerRunParseDeadlock(t *testing.T) {
	t.Parallel()
	for _, test := range []struct {
		name     string
		mapError func(error) error
	}{
		{"拒否に付け替える", func(error) error { return errors.ErrPrecondition }},
		{"飲み込む", func(error) error { return nil }},
	} {
		t.Run(test.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			b := newBalances(t, db, "owner_parse_a")
			other := newBalances(t, db, "owner_parse_b")
			tables := [2]string{b.table, other.table}
			var calls atomic.Int64
			failures := runConcurrent(t, func(ctx context.Context, actor int, pause func() error) error {
				_, err := b.manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (int, error) {
					calls.Add(1)
					if err := execute(ctx, "LOCK TABLE "+tables[actor]+" IN ACCESS EXCLUSIVE MODE"); err != nil {
						return 0, err
					}
					if err := pause(); err != nil {
						return 0, err
					}
					executor, err := rdb.ExecutorFromContext(ctx)
					if err != nil {
						return 0, err
					}
					rows, err := executor.Query(ctx, "SELECT n FROM "+tables[1-actor])
					if err != nil {
						return 0, test.mapError(err)
					}
					rows.Close()
					return 0, rows.Err()
				})
				return err
			})
			require.NoError(t, failures[0])
			require.NoError(t, failures[1])
			require.GreaterOrEqual(t, calls.Load(), int64(3))
		})
	}
}
