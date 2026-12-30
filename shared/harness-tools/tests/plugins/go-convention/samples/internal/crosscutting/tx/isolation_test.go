package tx_test

import (
	"context"
	"fmt"
	"log/slog"
	"os"
	"strings"
	"sync"
	"testing"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
)

// balances は、二つの残高（1番が10、2番が20）の表と、それを読み書きするマネージャーである。
// 処理の途中で、別の操作を初めから終わりまで動かし、決まった順の割り込みを起こす。
type balances struct {
	manager *tx.Manager
	reader  *tx.ReadManager
	pool    *pgxpool.Pool
	table   string
}

func newBalances(t *testing.T, table string) balances {
	t.Helper()
	config, err := pgxpool.ParseConfig(os.Getenv("DSN") + "?sslmode=disable")
	require.NoError(t, err)
	config.MaxConns = 3
	config.ConnConfig.RuntimeParams["enable_seqscan"] = "off" // 表の全体を読んだことになると、無関係な行の間でも競合する
	pool, err := pgxpool.NewWithConfig(t.Context(), config)
	require.NoError(t, err)
	t.Cleanup(pool.Close)
	logger := slog.New(slog.DiscardHandler)
	b := balances{manager: tx.NewPostgresManager(pool, logger), reader: tx.NewPostgresReadManager(pool, logger), pool: pool, table: table}
	b.reset(t)
	return b
}

func (b balances) reset(t *testing.T) {
	t.Helper()
	_, err := b.pool.Exec(t.Context(), "DROP TABLE IF EXISTS "+b.table+"; CREATE TABLE "+b.table+" (id int PRIMARY KEY, n int NOT NULL); INSERT INTO "+b.table+" VALUES (1, 10), (2, 20)")
	require.NoError(t, err)
}

func query(ctx context.Context, sql string) (int, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return 0, err
	}
	var n int
	err = executor.QueryRow(ctx, sql).Scan(&n)
	return n, rdb.Translate(ctx, err, nil)
}

func (b balances) get(ctx context.Context, id string) (int, error) {
	return query(ctx, "SELECT n FROM "+b.table+" WHERE id = "+id)
}

func (b balances) both(ctx context.Context) ([2]int, error) {
	first, err := b.get(ctx, "1")
	if err != nil {
		return [2]int{}, err
	}
	second, err := b.get(ctx, "2")
	return [2]int{first, second}, err
}

// stored は、確定した値を、トランザクションの外から読む。
func (b balances) stored(t *testing.T, sql string) int {
	t.Helper()
	var n int
	require.NoError(t, b.pool.QueryRow(t.Context(), sql+" FROM "+b.table).Scan(&n))
	return n
}

// run は、成立するはずの操作を動かす。
func (b balances) run(t *testing.T, level tx.Isolation, fn func(ctx context.Context) error) {
	t.Helper()
	_, err := b.manager.Run(t.Context(), tx.Options{Isolation: level}, func(ctx context.Context) (struct{}, error) {
		return struct{}{}, fn(ctx)
	})
	assert.NoError(t, err)
}

func (b balances) deposit(t *testing.T, level tx.Isolation) {
	t.Helper()
	b.run(t, level, func(ctx context.Context) error { return execute(ctx, "UPDATE "+b.table+" SET n = 40 WHERE id = 2") })
}

// lockAndReserve は、親の行をロックしてから数え、まだ無ければ行を足す。始めた後、ロックの前に、割り込みを一度だけ動かす。
func (b balances) lockAndReserve(t *testing.T, level tx.Isolation, lock, id string, interrupt func()) {
	t.Helper()
	interrupt = sync.OnceFunc(interrupt)
	b.run(t, level, func(ctx context.Context) error {
		if _, err := query(ctx, "SELECT 1"); err != nil { // スナップショットを取る。ロックを待つ文が取るのと同じである
			return err
		}
		interrupt()
		if _, err := query(ctx, strings.ReplaceAll(lock, "{table}", b.table)); err != nil {
			return err
		}
		taken, err := query(ctx, "SELECT count(*) FROM "+b.table+" WHERE id > 2")
		if err != nil || taken > 0 {
			return err
		}
		return execute(ctx, "INSERT INTO "+b.table+" VALUES ("+id+", 0)")
	})
}

// anomaly は、割り込みを起こし、異常が起きたかを返す場合である。
type anomaly struct {
	id          string
	name        string
	description string
	happens     func(t *testing.T, b balances, level tx.Isolation) bool
	want        []string // 異常が起きるレベル
}

// checkAnomalies は、異常ごとに、起きるレベルでは起き、起きないレベルでは起きないことを、DSN の指す PostgreSQL で確かめる。
// 起きる側も見ないと、割り込みが働いているかも、レベルが取り違えられていないかも分からない。
func checkAnomalies(t *testing.T, tests []anomaly, levels map[string]tx.Isolation) {
	t.Helper()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, fmt.Sprintf("isolation_%s_%d", tt.id, len(levels)))
			var got []string
			for name, level := range levels {
				b.reset(t)
				if tt.happens(t, b, level) {
					got = append(got, name)
				}
			}
			assert.ElementsMatch(t, tt.want, got)
		})
	}
}

func TestManagerRunIsolation(t *testing.T) {
	t.Parallel()
	checkAnomalies(t, snapshotAnomalies(), map[string]tx.Isolation{"READ COMMITTED": tx.ReadCommitted, "REPEATABLE READ": tx.RepeatableRead})
}

func snapshotAnomalies() []anomaly {
	return []anomaly{
		{
			id:   "d74f01",
			name: "二つの文の間に確定した変更は、READ COMMITTED でだけ見える",
			description: `Given: 一つ目の残高を読んだ
When: 別の Run が両方の残高を変えて確定し、二つ目の残高を読む
Then: READ COMMITTED だけが、変わる前の値と後の値を混ぜて返す`,
			happens: func(t *testing.T, b balances, level tx.Isolation) bool {
				t.Helper()
				interrupt := sync.OnceFunc(func() {
					b.run(t, level, func(ctx context.Context) error { return execute(ctx, "UPDATE "+b.table+" SET n = n + 1") })
				})
				var seen [2]int
				b.run(t, level, func(ctx context.Context) (err error) {
					if seen[0], err = b.get(ctx, "1"); err != nil {
						return err
					}
					interrupt()
					seen[1], err = b.get(ctx, "2")
					return err
				})
				return seen == [2]int{10, 21}
			},
			want: []string{"READ COMMITTED"},
		},
		{
			id:   "d74f02",
			name: "読んだ値に足して書くと、READ COMMITTED でだけ、相手の更新が消える",
			description: `Given: 残高を読んだ
When: 別の Run が同じ残高に1を足して確定し、読んだ値に1を足して書く
Then: READ COMMITTED だけが、1しか増えない`,
			happens: func(t *testing.T, b balances, level tx.Isolation) bool {
				t.Helper()
				interrupt := sync.OnceFunc(func() {
					b.run(t, level, func(ctx context.Context) error { return execute(ctx, "UPDATE "+b.table+" SET n = n + 1 WHERE id = 1") })
				})
				b.run(t, level, func(ctx context.Context) error {
					n, err := b.get(ctx, "1")
					if err != nil {
						return err
					}
					interrupt()
					executor, err := rdb.ExecutorFromContext(ctx)
					if err != nil {
						return err
					}
					_, err = executor.Exec(ctx, "UPDATE "+b.table+" SET n = $1 WHERE id = 1", n+1)
					return rdb.Translate(ctx, err, nil)
				})
				return b.stored(t, "SELECT min(n)") == 11
			},
			want: []string{"READ COMMITTED"},
		},
		{
			id:   "d74f06",
			name: "行をロックしてから数える形は、REPEATABLE READ に上げると破れる",
			description: `Given: 足せる行は一つだけで、数える前に同じ行をロックする
When: 一方が始めた後に、もう一方が行を足して確定し、一方がロックを取って数える
Then: REPEATABLE READ だけが、始めた時の件数を数えて、二つ目を足す`,
			happens: func(t *testing.T, b balances, level tx.Isolation) bool {
				t.Helper()
				const lock = "SELECT n FROM {table} WHERE id = 1 FOR UPDATE"
				b.lockAndReserve(t, level, lock, "3", func() { b.lockAndReserve(t, level, lock, "4", func() {}) })
				return b.stored(t, "SELECT count(*)") == 4
			},
			want: []string{"REPEATABLE READ"},
		},
	}
}

// readThrough は、Close を呼ばずに、Next が false になるまで読む。
func readThrough(ctx context.Context, sql string) error {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return err
	}
	rows, err := executor.Query(ctx, sql+" RETURNING n")
	if err != nil {
		return err
	}
	for rows.Next() { // 行は使わない
	}
	return rows.Err()
}

// TestManagerRunHiddenConflict は、処理が 40001 をどう返しても、同じレベルで初めからやり直すことを確かめる。
func TestManagerRunHiddenConflict(t *testing.T) {
	t.Parallel()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	tests := []struct {
		id          string
		name        string
		description string
		update      func(ctx context.Context, sql string) error
		hide        func(err error) error
	}{
		{
			id:   "d74f0b",
			name: "そのまま返したら、同じレベルでやり直す",
			description: `Given: 読んだ行を、別の Run が変えて確定した
When: 更新の 40001 を、そのまま返す
Then: 同じレベルでやり直し、成立する`,
			update: execute,
			hide:   func(err error) error { return err },
		},
		{
			id:   "d74f0c",
			name: "業務の拒否に付け替えても、やり直す",
			description: `Given: 読んだ行を、別の Run が変えて確定した
When: 更新の 40001 を、業務の拒否に付け替えて返す
Then: 同じレベルでやり直し、成立する`,
			update: execute,
			hide: func(err error) error {
				if err != nil {
					return errors.ErrPrecondition
				}
				return nil
			},
		},
		{
			id:   "d74f0d",
			name: "飲み込んでも、やり直す",
			description: `Given: 読んだ行を、別の Run が変えて確定した
When: 更新の 40001 を飲み込み、成功を返す
Then: 同じレベルでやり直し、成立する`,
			update: execute,
			hide:   func(error) error { return nil },
		},
		{
			id:   "d74f1c",
			name: "QueryRow の結果を飲み込んでも、やり直す",
			description: `Given: 読んだ行を、別の Run が変えて確定した
When: QueryRow で更新し、Scan の 40001 を飲み込み、成功を返す
Then: 同じレベルでやり直し、成立する`,
			update: func(ctx context.Context, sql string) error {
				_, err := query(ctx, sql+" RETURNING n")
				return err
			},
			hide: func(error) error { return nil },
		},
		{
			id:   "d74f1d",
			name: "Query の結果を飲み込んでも、やり直す",
			description: `Given: 読んだ行を、別の Run が変えて確定した
When: Query で更新し、行の終わりの 40001 を飲み込み、成功を返す
Then: 同じレベルでやり直し、成立する`,
			update: func(ctx context.Context, sql string) error {
				executor, err := rdb.ExecutorFromContext(ctx)
				if err != nil {
					return err
				}
				rows, err := executor.Query(ctx, sql+" RETURNING n")
				if err != nil {
					return err
				}
				_, err = pgx.CollectRows(rows, pgx.RowTo[int])
				return err
			},
			hide: func(error) error { return nil },
		},
		{
			id:   "d74f1e",
			name: "Close を呼ばずに読み切って、業務の拒否に付け替えても、やり直す",
			description: `Given: 読んだ行を、別の Run が変えて確定した
When: Query で更新し、Next が false になるまで読み、Err の 40001 を拒否に付け替える
Then: 同じレベルでやり直し、成立する`,
			update: readThrough,
			hide: func(err error) error {
				if err != nil {
					return errors.ErrPrecondition
				}
				return nil
			},
		},
		{
			id:   "d74f1f",
			name: "Close を呼ばずに読み切って、飲み込んでも、やり直す",
			description: `Given: 読んだ行を、別の Run が変えて確定した
When: Query で更新し、Next が false になるまで読み、Err を見ずに成功を返す
Then: 同じレベルでやり直し、成立する`,
			update: readThrough,
			hide:   func(error) error { return nil },
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, "isolation_"+tt.id)
			interrupt := sync.OnceFunc(func() { b.deposit(t, tx.RepeatableRead) })
			var levels []string

			b.run(t, tx.RepeatableRead, func(ctx context.Context) error {
				executor, err := rdb.ExecutorFromContext(ctx)
				if err != nil {
					return err
				}
				var level string
				if err := executor.QueryRow(ctx, "SELECT current_setting('transaction_isolation')").Scan(&level); err != nil {
					return err
				}
				levels = append(levels, level)
				interrupt()
				return tt.hide(tt.update(ctx, "UPDATE "+b.table+" SET n = n + 1 WHERE id = 2"))
			})

			assert.Equal(t, []string{"repeatable read", "repeatable read"}, levels)
			assert.Equal(t, 41, b.stored(t, "SELECT max(n)"))
		})
	}
}

// TestManagerFixesGuarantee は、処理の中の SQL が、始めたレベルも READ ONLY も変えられないことを確かめる。
func TestManagerFixesGuarantee(t *testing.T) {
	t.Parallel()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	run := func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
		return b.manager.Run(ctx, tx.Options{Isolation: tx.RepeatableRead}, fn)
	}
	read := func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
		return b.reader.Read(ctx, tx.Options{Isolation: tx.RepeatableRead}, fn)
	}
	tests := []struct {
		id           string
		name         string
		description  string
		begin        func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error)
		sql          []string // {table} は表の名前
		wantSQLState string
	}{
		{
			id:   "d74f0e",
			name: "Run の分離レベルを下げられない",
			description: `Given: REPEATABLE READ で始めた
When: 最初の SQL で READ COMMITTED に下げる
Then: PostgreSQL が拒む`,
			begin: run, sql: []string{"SET TRANSACTION ISOLATION LEVEL READ COMMITTED"},
			wantSQLState: "25001",
		},
		{
			id:   "d74f0f",
			name: "Read で書けるようにできない",
			description: `Given: Read で始めた
When: 最初の SQL で READ WRITE に変え、行を足す
Then: PostgreSQL が拒み、行は残らない`,
			begin: read, sql: []string{"SET TRANSACTION READ WRITE", "INSERT INTO {table} VALUES (3, 0)"},
			wantSQLState: "25001",
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, "isolation_"+tt.id)

			_, err := tt.begin(b, t.Context(), func(ctx context.Context) (int, error) {
				for _, sql := range tt.sql {
					if err := execute(ctx, strings.ReplaceAll(sql, "{table}", b.table)); err != nil {
						return 0, err
					}
				}
				return 7, nil
			})

			require.Error(t, err)
			assert.Equal(t, tt.wantSQLState, rdb.SQLState(err))
			assert.Equal(t, 2, b.stored(t, "SELECT count(*)"))
		})
	}
}

// started は、始め方と、始まったトランザクションの性質（分離レベル、READ ONLY、DEFERRABLE）である。
type started struct {
	id          string
	name        string
	description string
	start       func(ctx context.Context, pool *pgxpool.Pool) (string, error)
	want        string
}

func characteristics(ctx context.Context) (string, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return "", err
	}
	var got string
	err = executor.QueryRow(ctx, "SELECT concat_ws(' ', current_setting('transaction_isolation'), current_setting('transaction_read_only'), current_setting('transaction_deferrable'))").Scan(&got)
	return got, err
}

func startRun(level tx.Isolation) func(context.Context, *pgxpool.Pool) (string, error) {
	return func(ctx context.Context, pool *pgxpool.Pool) (string, error) {
		return tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler)).Run(ctx, tx.Options{Isolation: level}, characteristics)
	}
}

func startRead(level tx.Isolation) func(context.Context, *pgxpool.Pool) (string, error) {
	return func(ctx context.Context, pool *pgxpool.Pool) (string, error) {
		return tx.NewPostgresReadManager(pool, slog.New(slog.DiscardHandler)).Read(ctx, tx.Options{Isolation: level}, characteristics)
	}
}

// checkStarted は、接続の既定がどうであっても、始めるトランザクションの性質が変わらないことを確かめる。
func checkStarted(t *testing.T, tests []started) {
	t.Helper()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	defaults := []string{
		"default_transaction_isolation=serializable&default_transaction_read_only=on&default_transaction_deferrable=on",
		"default_transaction_isolation=read%20committed&default_transaction_read_only=off&default_transaction_deferrable=on",
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			for _, params := range defaults {
				pool, err := pgxpool.New(t.Context(), os.Getenv("DSN")+"?sslmode=disable&"+params)
				require.NoError(t, err)

				got, err := tt.start(t.Context(), pool)

				pool.Close()
				require.NoError(t, err)
				assert.Equal(t, tt.want, got, params)
			}
		})
	}
}

func TestManagerIgnoresSessionDefaults(t *testing.T) {
	t.Parallel()
	checkStarted(t, []started{
		{
			id: "d74f25", name: "Run の READ COMMITTED", start: startRun(tx.ReadCommitted), want: "read committed off off",
			description: "Given: 接続の既定が、選ぶ性質と違う\nWhen: ReadCommitted の Run を始める\nThen: READ COMMITTED、READ WRITE、NOT DEFERRABLE で動く",
		},
		{
			id: "d74f26", name: "Run の REPEATABLE READ", start: startRun(tx.RepeatableRead), want: "repeatable read off off",
			description: "Given: 接続の既定が、選ぶ性質と違う\nWhen: RepeatableRead の Run を始める\nThen: REPEATABLE READ、READ WRITE、NOT DEFERRABLE で動く",
		},
		{
			id: "d74f28", name: "Read の REPEATABLE READ", start: startRead(tx.RepeatableRead), want: "repeatable read on off",
			description: "Given: 接続の既定が、選ぶ性質と違う\nWhen: RepeatableRead の Read を始める\nThen: REPEATABLE READ、READ ONLY、NOT DEFERRABLE で動く",
		},
		{
			id: "d74f2a", name: "Read の READ COMMITTED", start: startRead(tx.ReadCommitted), want: "read committed on off",
			description: "Given: 接続の既定が、選ぶ性質と違う\nWhen: ReadCommitted の Read を始める\nThen: READ COMMITTED、READ ONLY、NOT DEFERRABLE で動く",
		},
	})
}

// TestExecutorHidesTransaction は、ctx から取り出した値を、型アサーションでトランザクションにも接続にも戻せないことを確かめる。
func TestExecutorHidesTransaction(t *testing.T) {
	t.Parallel()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	tests := []struct {
		id          string
		name        string
		description string
		take        func(ctx context.Context) (rdb.Executor, error)
	}{
		{
			id:   "d74f14",
			name: "ExecutorFromContext の値から、取り出せない",
			description: `Given: Run の処理の中にいる
When: 取り出した値と、問い合わせの結果を、終わらせる操作と接続を持つ型へアサーションする
Then: どれも失敗する`,
			take: rdb.ExecutorFromContext,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, "isolation_"+tt.id)
			b.run(t, tx.RepeatableRead, func(ctx context.Context) error {
				executor, err := tt.take(ctx)
				if err != nil {
					return err
				}
				row := executor.QueryRow(ctx, "SELECT 1")
				var n int
				if err := row.Scan(&n); err != nil {
					return err
				}
				rows, err := executor.Query(ctx, "SELECT 1")
				if err != nil {
					return err
				}
				defer rows.Close()
				for _, value := range []any{executor, row, rows} {
					_, whole := value.(pgx.Tx)
					_, commits := value.(interface {
						Commit(ctx context.Context) error
					})
					_, begins := value.(interface {
						Begin(ctx context.Context) (pgx.Tx, error)
					})
					assert.False(t, whole || commits || begins, "%T", value)
					if holder, ok := value.(interface{ Conn() *pgx.Conn }); ok {
						assert.Nil(t, holder.Conn(), "%T", value)
					}
				}
				for rows.Next() {
					if err := rows.Scan(&n); err != nil {
						return err
					}
				}
				return rows.Err()
			})
		})
	}
}
