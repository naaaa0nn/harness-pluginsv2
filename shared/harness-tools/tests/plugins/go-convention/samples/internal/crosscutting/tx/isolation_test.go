package tx_test

import (
	"context"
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

// withdraw は、10 を引き出す。二つの合計が 40 に足りなければ、手数料の 1 も引く。読んだ後に、割り込みを一度だけ動かす。
func (b balances) withdraw(t *testing.T, level tx.Isolation, interrupt func()) {
	t.Helper()
	interrupt = sync.OnceFunc(interrupt)
	b.run(t, level, func(ctx context.Context) error {
		read, err := b.both(ctx)
		if err != nil {
			return err
		}
		interrupt()
		if read[0]+read[1] < 40 {
			return execute(ctx, "UPDATE "+b.table+" SET n = n - 11 WHERE id = 1")
		}
		return execute(ctx, "UPDATE "+b.table+" SET n = n - 10 WHERE id = 1")
	})
}

func (b balances) deposit(t *testing.T, level tx.Isolation) {
	t.Helper()
	b.run(t, level, func(ctx context.Context) error { return execute(ctx, "UPDATE "+b.table+" SET n = 40 WHERE id = 2") })
}

// impossible は、手数料の付いた引き出しと、入金の後で引き出しの前の残高が、両立したかを返す。
// 手数料が付くのは入金より前に引き出した時だけなので、どの順に一つずつ動かしても両立しない。
func (b balances) impossible(t *testing.T, seen [2]int) bool {
	t.Helper()
	return seen == [2]int{10, 40} && b.stored(t, "SELECT min(n)") == -1
}

// TestManagerRunIsolation は、異常ごとに、起きるレベルでは起き、起きないレベルでは起きないことを、DSN の指す PostgreSQL で確かめる。
// 起きる側も見ないと、割り込みが働いているかも、レベルが取り違えられていないかも分からない。
func TestManagerRunIsolation(t *testing.T) {
	t.Parallel()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	tests := []struct {
		id          string
		name        string
		description string
		anomaly     func(t *testing.T, b balances, level tx.Isolation) bool
		want        []tx.Isolation // 異常が起きるレベル
	}{
		{
			id:   "d74f01",
			name: "二つの文の間に確定した変更は、READ COMMITTED でだけ見える",
			description: `Given: 一つ目の残高を読んだ
When: 別の Run が両方の残高を変えて確定し、二つ目の残高を読む
Then: READ COMMITTED だけが、変わる前の値と後の値を混ぜて返す`,
			anomaly: func(t *testing.T, b balances, level tx.Isolation) bool {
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
			want: []tx.Isolation{tx.ReadCommitted},
		},
		{
			id:   "d74f02",
			name: "読んだ値に足して書くと、READ COMMITTED でだけ、相手の更新が消える",
			description: `Given: 残高を読んだ
When: 別の Run が同じ残高に1を足して確定し、読んだ値に1を足して書く
Then: READ COMMITTED だけが、1しか増えない`,
			anomaly: func(t *testing.T, b balances, level tx.Isolation) bool {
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
			want: []tx.Isolation{tx.ReadCommitted},
		},
		{
			id:   "d74f03",
			name: "互いに相手の行を読んで自分の行を変えると、SERIALIZABLE だけが防ぐ",
			description: `Given: もう一方が 0 でない時だけ、自分を 0 にできる
When: 二つの Run が、互いの変更の前に両方を読み、別々の行を 0 にする
Then: SERIALIZABLE だけが、両方とも 0 になることを防ぐ`,
			anomaly: func(t *testing.T, b balances, level tx.Isolation) bool {
				t.Helper()
				leave := func(id string, interrupt func()) {
					interrupt = sync.OnceFunc(interrupt)
					b.run(t, level, func(ctx context.Context) error {
						read, err := b.both(ctx)
						if err != nil || read[0] == 0 || read[1] == 0 {
							return err
						}
						interrupt()
						return execute(ctx, "UPDATE "+b.table+" SET n = 0 WHERE id = "+id)
					})
				}
				leave("1", func() { leave("2", func() {}) })
				return b.stored(t, "SELECT max(n)") == 0
			},
			want: []tx.Isolation{tx.ReadCommitted, tx.RepeatableRead},
		},
		{
			id:   "d74f04",
			name: "まだ無い行を数えて足すと、SERIALIZABLE だけが上限を守る",
			description: `Given: 足せる行は一つだけで、まだ無い
When: 二つの Run が、互いの追加の前に数え、別々の行を足す
Then: SERIALIZABLE だけが、二つ入ることを防ぐ`,
			anomaly: func(t *testing.T, b balances, level tx.Isolation) bool {
				t.Helper()
				reserve := func(id string, interrupt func()) {
					interrupt = sync.OnceFunc(interrupt)
					b.run(t, level, func(ctx context.Context) error {
						taken, err := query(ctx, "SELECT count(*) FROM "+b.table+" WHERE id > 2")
						if err != nil || taken > 0 {
							return err
						}
						interrupt()
						return execute(ctx, "INSERT INTO "+b.table+" VALUES ("+id+", 0)")
					})
				}
				reserve("3", func() { reserve("4", func() {}) })
				return b.stored(t, "SELECT count(*)") == 4
			},
			want: []tx.Isolation{tx.ReadCommitted, tx.RepeatableRead},
		},
		{
			id:   "d74f05",
			name: "error で返した拒否も、SERIALIZABLE なら、起こりえない組み合わせから決まらない",
			description: `Given: 引き出す Run が、入金の前の残高を読んだ
When: 入金が確定し、別の Run が残高を見て拒否を error で返した後に、引き出しが手数料を引く
Then: SERIALIZABLE だけが、拒否の根拠と手数料が両立することを防ぐ`,
			anomaly: func(t *testing.T, b balances, level tx.Isolation) bool {
				t.Helper()
				refusal := errors.Define(errors.ErrPrecondition, "refused", "断る")
				var seen [2]int
				b.withdraw(t, level, func() {
					b.deposit(t, level)
					_, err := b.manager.Run(t.Context(), tx.Options{Isolation: level}, func(ctx context.Context) (_ int, err error) {
						if seen, err = b.both(ctx); err != nil {
							return 0, err
						}
						return 0, refusal
					})
					assert.ErrorIs(t, err, refusal)
				})
				return b.impossible(t, seen)
			},
			want: []tx.Isolation{tx.ReadCommitted, tx.RepeatableRead},
		},
		{
			id:   "d74f06",
			name: "行をロックしてから数える形は、REPEATABLE READ に上げると破れる",
			description: `Given: 足せる行は一つだけで、数える前に同じ行をロックする
When: 一方が始めた後に、もう一方が行を足して確定し、一方がロックを取って数える
Then: REPEATABLE READ だけが、始めた時の件数を数えて、二つ目を足す`,
			anomaly: func(t *testing.T, b balances, level tx.Isolation) bool {
				t.Helper()
				reserve := func(id string, interrupt func()) {
					interrupt = sync.OnceFunc(interrupt)
					b.run(t, level, func(ctx context.Context) error {
						if _, err := query(ctx, "SELECT 1"); err != nil { // スナップショットを取る。ロックを待つ文が取るのと同じである
							return err
						}
						interrupt()
						if _, err := query(ctx, "SELECT n FROM "+b.table+" WHERE id = 1 FOR UPDATE"); err != nil {
							return err
						}
						taken, err := query(ctx, "SELECT count(*) FROM "+b.table+" WHERE id > 2")
						if err != nil || taken > 0 {
							return err
						}
						return execute(ctx, "INSERT INTO "+b.table+" VALUES ("+id+", 0)")
					})
				}
				reserve("3", func() { reserve("4", func() {}) })
				return b.stored(t, "SELECT count(*)") == 4
			},
			want: []tx.Isolation{tx.RepeatableRead},
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, "isolation_"+tt.id)
			var got []tx.Isolation
			for _, level := range []tx.Isolation{tx.ReadCommitted, tx.RepeatableRead, tx.Serializable} {
				b.reset(t)
				if tt.anomaly(t, b, level) {
					got = append(got, level)
				}
			}
			assert.Equal(t, tt.want, got)
		})
	}
}

// TestReadManagerIsolation は、書き込みが全部 SERIALIZABLE の時に、読み方ごとに、直列に説明できない答えが返るかを確かめる。
func TestReadManagerIsolation(t *testing.T) {
	t.Parallel()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	tests := []struct {
		id          string
		name        string
		description string
		read        func(b balances, ctx context.Context, fn func(context.Context) ([2]int, error)) ([2]int, error)
		want        bool
	}{
		{
			id:   "d74f07",
			name: "Read は、直列に説明できない答えを返しうる",
			description: `Given: 引き出す Run が、入金の前の残高を読んだ
When: 入金が確定し、Read で両方の残高を読んだ後に、引き出しが手数料を引く
Then: 読んだ残高と手数料は、どの順に一つずつ動かしても両立しない`,
			read: func(b balances, ctx context.Context, fn func(context.Context) ([2]int, error)) ([2]int, error) {
				return b.reader.Read(ctx, fn)
			},
			want: true,
		},
		{
			id:   "d74f08",
			name: "ReadSerializable は、直列に説明できる答えだけを返す",
			description: `Given: 引き出す Run が、入金の前の残高を読んだ
When: 入金が確定し、ReadSerializable で両方の残高を読んだ後に、引き出しが確定する
Then: 引き出しがやり直され、読んだ残高と両立する`,
			read: func(b balances, ctx context.Context, fn func(context.Context) ([2]int, error)) ([2]int, error) {
				return b.reader.ReadSerializable(ctx, fn)
			},
			want: false,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, "isolation_"+tt.id)
			var seen [2]int

			b.withdraw(t, tx.Serializable, func() {
				b.deposit(t, tx.Serializable)
				var err error
				seen, err = tt.read(b, t.Context(), b.both)
				assert.NoError(t, err)
			})

			assert.Equal(t, [2]int{10, 40}, seen)
			assert.Equal(t, tt.want, b.impossible(t, seen))
		})
	}
}

// TestManagerRunUniqueKey は、SERIALIZABLE で一意のキーを足す経路が、先に行の有無を読むかで、答えが変わることを確かめる。
func TestManagerRunUniqueKey(t *testing.T) {
	t.Parallel()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	duplicated := errors.Define(errors.ErrAlreadyExists, "duplicated", "すでにある")
	tests := []struct {
		id          string
		name        string
		description string
		look        bool
		wantErr     error
	}{
		{
			id:   "d74f09",
			name: "どちらも先に読まなければ、一つずつ動かせば起きない重複が届く",
			description: `Given: 残高が10の時だけキーを足す Run が、残高を読んだ
When: 別の Run が残高を変えて同じキーを足し、確定してから、キーを足す
Then: 残高を見れば足さなかったはずなのに、重複として拒まれる`,
			look: false, wantErr: duplicated,
		},
		{
			id:   "d74f0a",
			name: "どちらも先に読めば、やり直して、正しい答えになる",
			description: `Given: 残高が10の時だけキーを足す Run が、残高を読んだ
When: 別の Run が残高を変えて同じキーを足し、確定してから、キーの有無を読んで足す
Then: 初めからやり直し、残高が10でないので足さない`,
			look: true, wantErr: nil,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, "isolation_"+tt.id)
			_, err := b.pool.Exec(t.Context(), "DROP TABLE IF EXISTS "+b.table+"_key; CREATE TABLE "+b.table+"_key (id int PRIMARY KEY)")
			require.NoError(t, err)
			add := func(ctx context.Context) error {
				if tt.look {
					if _, err := query(ctx, "SELECT count(*) FROM "+b.table+"_key WHERE id = 3"); err != nil {
						return err
					}
				}
				executor, err := rdb.ExecutorFromContext(ctx)
				if err != nil {
					return err
				}
				_, err = executor.Exec(ctx, "INSERT INTO "+b.table+"_key VALUES (3)")
				return rdb.Translate(ctx, err, rdb.Constraints{b.table + "_key_pkey": duplicated})
			}
			interrupt := sync.OnceFunc(func() {
				b.run(t, tx.Serializable, func(ctx context.Context) error {
					if err := execute(ctx, "UPDATE "+b.table+" SET n = 11 WHERE id = 1"); err != nil {
						return err
					}
					return add(ctx)
				})
			})

			_, err = b.manager.Run(t.Context(), tx.Options{Isolation: tx.Serializable}, func(ctx context.Context) (int, error) {
				n, err := b.get(ctx, "1")
				if err != nil || n != 10 {
					return 0, err
				}
				interrupt()
				return 0, add(ctx)
			})

			require.ErrorIs(t, err, tt.wantErr)
		})
	}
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
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, "isolation_"+tt.id)
			interrupt := sync.OnceFunc(func() { b.deposit(t, tx.Serializable) })
			var levels []string

			b.run(t, tx.Serializable, func(ctx context.Context) error {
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

			assert.Equal(t, []string{"serializable", "serializable"}, levels)
			assert.Equal(t, 41, b.stored(t, "SELECT max(n)"))
		})
	}
}

// TestManagerFixesGuarantee は、処理の中の SQL が、始めたレベルも READ ONLY も終わりも、気づかれずに変えられないことを確かめる。
func TestManagerFixesGuarantee(t *testing.T) {
	t.Parallel()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	run := func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
		return b.manager.Run(ctx, tx.Options{Isolation: tx.Serializable}, fn)
	}
	read := func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
		return b.reader.Read(ctx, fn)
	}
	readSerializable := func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
		return b.reader.ReadSerializable(ctx, fn)
	}
	const conflict = "DO $$ BEGIN RAISE EXCEPTION 'x' USING ERRCODE = '40001'; END $$"
	tests := []struct {
		id           string
		name         string
		description  string
		begin        func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error)
		sql          []string // {table} は表の名前
		wantSQLState string
		wantEnded    bool
		wantRows     int
	}{
		{
			id:   "d74f0e",
			name: "Run の分離レベルを下げられない",
			description: `Given: SERIALIZABLE で始めた
When: 最初の SQL で READ COMMITTED に下げる
Then: PostgreSQL が拒む`,
			begin: run, sql: []string{"SET TRANSACTION ISOLATION LEVEL READ COMMITTED"},
			wantSQLState: "25001", wantEnded: false, wantRows: 2,
		},
		{
			id:   "d74f0f",
			name: "Read で書けるようにできない",
			description: `Given: Read で始めた
When: 最初の SQL で READ WRITE に変え、行を足す
Then: PostgreSQL が拒み、行は残らない`,
			begin: read, sql: []string{"SET TRANSACTION READ WRITE", "INSERT INTO {table} VALUES (3, 0)"},
			wantSQLState: "25001", wantEnded: false, wantRows: 2,
		},
		{
			id:   "d74f10",
			name: "ReadSerializable で書けない",
			description: `Given: ReadSerializable で始めた
When: 行を足す
Then: 読み取り専用として拒まれる`,
			begin: readSerializable, sql: []string{"INSERT INTO {table} VALUES (3, 0)"},
			wantSQLState: "25006", wantEnded: false, wantRows: 2,
		},
		{
			id:   "d74f11",
			name: "確定して次を始めても、成立と答えない",
			description: `Given: 行を一つ足した
When: COMMIT AND CHAIN を出し、成功を返す
Then: 処理が終わらせたので、成否が不明
  And: 行は残っている`,
			begin: run, sql: []string{"INSERT INTO {table} VALUES (3, 0)", "COMMIT AND CHAIN"},
			wantSQLState: "", wantEnded: true, wantRows: 3,
		},
		{
			id:   "d74f12",
			name: "取り消して次を始めても、成立と答えない",
			description: `Given: 行を一つ足した
When: ROLLBACK AND CHAIN を出し、成功を返す
Then: 処理が終わらせたので、成否が不明
  And: 行は残らない`,
			begin: run, sql: []string{"INSERT INTO {table} VALUES (3, 0)", "ROLLBACK AND CHAIN"},
			wantSQLState: "", wantEnded: true, wantRows: 2,
		},
		{
			id:   "d74f13",
			name: "確定した後の 40001 で、やり直して二重に確定しない",
			description: `Given: 行を一つ足した
When: COMMIT AND CHAIN を出した後に、40001 が起きる
Then: 処理が終わらせたので、成否が不明
  And: 足した行は一つだけである`,
			begin: run, sql: []string{"INSERT INTO {table} SELECT max(id) + 1, 0 FROM {table}", "COMMIT AND CHAIN", conflict},
			wantSQLState: "", wantEnded: true, wantRows: 3,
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
			assert.Equal(t, tt.wantEnded, errors.Is(err, tx.ErrEnded))
			assert.Equal(t, tt.wantRows, b.stored(t, "SELECT count(*)"))
		})
	}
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
		{
			id:   "d74f15",
			name: "SerializableExecutorFromContext の値から、取り出せない",
			description: `Given: Run の処理の中にいる
When: 取り出した値と、問い合わせの結果を、終わらせる操作と接続を持つ型へアサーションする
Then: どれも失敗する`,
			take: rdb.SerializableExecutorFromContext,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, "isolation_"+tt.id)
			b.run(t, tx.Serializable, func(ctx context.Context) error {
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

// TestSerializableExecutorFromContext は、SERIALIZABLE を要求する口が、違うレベルの中では失敗することを確かめる。
func TestSerializableExecutorFromContext(t *testing.T) {
	t.Parallel()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	type call = func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error)
	run := func(level tx.Isolation) call {
		return func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
			return b.manager.Run(ctx, tx.Options{Isolation: level}, fn)
		}
	}
	tests := []struct {
		id          string
		name        string
		description string
		begin       call
		wantErr     error
	}{
		{
			id: "d74f16", name: "READ COMMITTED の Run では、失敗する",
			description: "Given: READ COMMITTED の Run の中にいる\nWhen: SERIALIZABLE を要求して取り出す\nThen: 書いた人の誤りとして、内部エラー",
			begin:       run(tx.ReadCommitted), wantErr: rdb.ErrNotSerializable,
		},
		{
			id: "d74f17", name: "REPEATABLE READ の Run では、失敗する",
			description: "Given: REPEATABLE READ の Run の中にいる\nWhen: SERIALIZABLE を要求して取り出す\nThen: 書いた人の誤りとして、内部エラー",
			begin:       run(tx.RepeatableRead), wantErr: rdb.ErrNotSerializable,
		},
		{
			id: "d74f18", name: "Read では、失敗する",
			description: "Given: Read の中にいる\nWhen: SERIALIZABLE を要求して取り出す\nThen: 書いた人の誤りとして、内部エラー",
			begin: func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
				return b.reader.Read(ctx, fn)
			},
			wantErr: rdb.ErrNotSerializable,
		},
		{
			id: "d74f19", name: "トランザクションの外では、失敗する",
			description: "Given: トランザクションの外にいる\nWhen: SERIALIZABLE を要求して取り出す\nThen: トランザクションが無いとして、内部エラー",
			begin: func(_ balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
				return fn(ctx)
			},
			wantErr: rdb.ErrNoTransaction,
		},
		{
			id: "d74f1a", name: "SERIALIZABLE の Run では、取り出せる",
			description: "Given: SERIALIZABLE の Run の中にいる\nWhen: SERIALIZABLE を要求して取り出す\nThen: 読める",
			begin:       run(tx.Serializable), wantErr: nil,
		},
		{
			id: "d74f1b", name: "ReadSerializable では、取り出せる",
			description: "Given: ReadSerializable の中にいる\nWhen: SERIALIZABLE を要求して取り出す\nThen: 読める",
			begin: func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
				return b.reader.ReadSerializable(ctx, fn)
			},
			wantErr: nil,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, "isolation_"+tt.id)

			_, err := tt.begin(b, t.Context(), func(ctx context.Context) (int, error) {
				executor, err := rdb.SerializableExecutorFromContext(ctx)
				if err != nil {
					return 0, err
				}
				var level string
				if err := executor.QueryRow(ctx, "SELECT current_setting('transaction_isolation')").Scan(&level); err != nil {
					return 0, err
				}
				assert.Equal(t, "serializable", level) // 覚えたレベルと、DB の実際のレベルが同じである
				return 0, nil
			})

			require.ErrorIs(t, err, tt.wantErr)
		})
	}
}
