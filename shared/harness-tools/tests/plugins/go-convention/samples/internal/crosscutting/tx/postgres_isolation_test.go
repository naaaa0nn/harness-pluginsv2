package tx_test

import (
	"context"
	"log/slog"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
)

type isolationProbe struct {
	t        *testing.T
	observer *pgxpool.Conn
	a, b     pgx.Tx
}

func (p isolationProbe) value(ctx context.Context, conn pgx.Tx, sql string) int {
	p.t.Helper()
	var n int
	require.NoError(p.t, conn.QueryRow(ctx, sql).Scan(&n))
	return n
}

func (p isolationProbe) exec(ctx context.Context, conn pgx.Tx, sql string) {
	p.t.Helper()
	_, err := conn.Exec(ctx, sql)
	require.NoError(p.t, err)
}

func (p isolationProbe) committed(ctx context.Context, sql string) int {
	p.t.Helper()
	var n int
	require.NoError(p.t, p.observer.QueryRow(ctx, sql).Scan(&n))
	return n
}

// TestPostgresIsolationObservesAnomalies は、マネージャーが隠すリトライ前の SQLSTATE を観測する。
func TestPostgresIsolationObservesAnomalies(t *testing.T) {
	t.Parallel()
	const readOne = "SELECT n FROM iso_probe WHERE id=1"
	const count = "SELECT count(*) FROM iso_probe"
	const sum = "SELECT sum(n) FROM iso_probe"
	const committedUpdate = "UPDATE iso_probe SET n=11 WHERE id=1"
	for _, level := range []pgx.TxIsoLevel{pgx.ReadUncommitted, pgx.ReadCommitted, pgx.RepeatableRead, pgx.Serializable} {
		snapshot := level == pgx.RepeatableRead || level == pgx.Serializable
		for _, test := range []struct {
			name  string
			probe func(context.Context, isolationProbe)
		}{
			{"dirty read", func(ctx context.Context, p isolationProbe) {
				p.exec(ctx, p.b, committedUpdate)
				require.Equal(t, 10, p.value(ctx, p.a, readOne))
				require.NoError(t, p.b.Rollback(ctx))
				require.NoError(t, p.a.Commit(ctx))
				require.Equal(t, 10, p.committed(ctx, readOne))
			}},
			{"nonrepeatable read", func(ctx context.Context, p isolationProbe) {
				require.Equal(t, 10, p.value(ctx, p.a, readOne))
				p.exec(ctx, p.b, committedUpdate)
				require.NoError(t, p.b.Commit(ctx))
				want := 11
				if snapshot {
					want = 10
				}
				require.Equal(t, want, p.value(ctx, p.a, readOne))
				require.NoError(t, p.a.Commit(ctx))
				require.Equal(t, 11, p.committed(ctx, readOne))
			}},
			{"phantom read", func(ctx context.Context, p isolationProbe) {
				require.Equal(t, 2, p.value(ctx, p.a, count))
				p.exec(ctx, p.b, "INSERT INTO iso_probe (id,n) VALUES (3,30)")
				require.NoError(t, p.b.Commit(ctx))
				want := 3
				if snapshot {
					want = 2
				}
				require.Equal(t, want, p.value(ctx, p.a, count))
				require.NoError(t, p.a.Commit(ctx))
				require.Equal(t, 3, p.committed(ctx, count))
			}},
			{"lost update", func(ctx context.Context, p isolationProbe) {
				require.Equal(t, 10, p.value(ctx, p.a, readOne))
				require.Equal(t, 10, p.value(ctx, p.b, readOne))
				p.exec(ctx, p.b, committedUpdate)
				require.NoError(t, p.b.Commit(ctx))
				_, err := p.a.Exec(ctx, committedUpdate) // A も読んだ 10 に 1 を加えた
				if snapshot {
					require.Equal(t, "40001", rdb.SQLState(err), "古いスナップショットからの更新")
					require.NoError(t, p.a.Rollback(ctx))
				} else {
					require.NoError(t, err)
					require.NoError(t, p.a.Commit(ctx))
				}
				require.Equal(t, 11, p.committed(ctx, readOne))
			}},
			{"write skew", func(ctx context.Context, p isolationProbe) {
				require.Equal(t, 30, p.value(ctx, p.a, sum))
				require.Equal(t, 30, p.value(ctx, p.b, sum))
				// 事前条件は残りが正であること。どちらも相手の値を読み、別の行を書く。
				p.exec(ctx, p.a, "UPDATE iso_probe SET n=0 WHERE id=1")
				require.NoError(t, p.a.Commit(ctx))
				_, err := p.b.Exec(ctx, "UPDATE iso_probe SET n=0 WHERE id=2")
				// PostgreSQL は文の実行時にも COMMIT 時にも直列化失敗を返しうる。
				if err == nil {
					err = p.b.Commit(ctx)
				}
				if level == pgx.Serializable {
					require.Equal(t, "40001", rdb.SQLState(err))
					require.Equal(t, 20, p.committed(ctx, sum))
				} else {
					require.NoError(t, err)
					require.Zero(t, p.committed(ctx, sum), "両方が成立して、合計が正でなくなる")
				}
			}},
		} {
			t.Run(string(level)+"/"+test.name, func(t *testing.T) {
				t.Parallel()
				ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
				defer cancel()
				pool := connect(t, suite.NewDatabase(t), 3)
				defer pool.Close()
				observer, err := pool.Acquire(ctx)
				require.NoError(t, err)
				defer observer.Release()
				_, err = observer.Exec(ctx, "DROP TABLE IF EXISTS iso_probe; CREATE TABLE iso_probe (id int PRIMARY KEY, n int); INSERT INTO iso_probe VALUES (1,10),(2,20)")
				require.NoError(t, err)
				opts := pgx.TxOptions{IsoLevel: level}
				a, err := pool.BeginTx(ctx, opts)
				require.NoError(t, err)
				defer rollbackProbe(a)
				b, err := pool.BeginTx(ctx, opts)
				require.NoError(t, err)
				defer rollbackProbe(b)
				test.probe(ctx, isolationProbe{t, observer, a, b})
			})
		}
	}
}

func rollbackProbe(transaction pgx.Tx) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	_ = transaction.Rollback(ctx) //nolint:errcheck // 終了済みのトランザクションにも適用する
}

func TestManagerRunDoesNotRetryNonRetryable(t *testing.T) {
	t.Parallel()
	refused := errors.Define(errors.ErrPrecondition, "probe_refused", "試験の拒否")
	for _, test := range []struct {
		name      string
		state     string
		statement string
	}{
		{"NOWAIT", "55P03", "SELECT n FROM retry_probe WHERE id=1 FOR UPDATE NOWAIT"},
		{"一意制約", "23505", "INSERT INTO retry_probe VALUES (2,0)"},
		{"拒否", "", ""},
	} {
		t.Run(test.name, func(t *testing.T) {
			t.Parallel()
			ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
			defer cancel()
			pool := connect(t, suite.NewDatabase(t), 3)
			defer pool.Close()
			_, err := pool.Exec(ctx, "DROP TABLE IF EXISTS retry_probe; CREATE TABLE retry_probe (id int PRIMARY KEY, n int); INSERT INTO retry_probe VALUES (1,10),(2,20)")
			require.NoError(t, err)
			holder, err := pool.Begin(ctx)
			require.NoError(t, err)
			defer rollbackProbe(holder)
			_, err = holder.Exec(ctx, "UPDATE retry_probe SET n=100 WHERE id=1")
			require.NoError(t, err)

			manager := tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler))
			calls := 0
			_, err = manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (struct{}, error) {
				calls++
				if err := execute(ctx, "INSERT INTO retry_probe VALUES (3,30)"); err != nil {
					return struct{}{}, err
				}
				if test.statement == "" {
					return struct{}{}, refused
				}
				return struct{}{}, execute(ctx, test.statement)
			})

			if test.state == "" {
				require.ErrorIs(t, err, refused)
			} else {
				require.Equal(t, test.state, rdb.SQLState(err))
			}
			require.Equal(t, 1, calls)
			var count int
			require.NoError(t, pool.QueryRow(ctx, "SELECT count(*) FROM retry_probe").Scan(&count))
			require.Equal(t, 2, count)
		})
	}
}

func TestManagerRunStopsAfterRepeatedSerializationFailure(t *testing.T) {
	t.Parallel()
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()
	pool := connect(t, suite.NewDatabase(t), 3)
	defer pool.Close()
	const attempts = 10 // トランザクション管理の契約の上限
	_, err := pool.Exec(ctx, "DROP TABLE IF EXISTS retry_limit_probe; CREATE TABLE retry_limit_probe (n int); INSERT INTO retry_limit_probe VALUES (0)")
	require.NoError(t, err)
	manager := tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler))
	var read []int
	_, err = manager.Run(ctx, tx.Options{Isolation: tx.RepeatableRead}, func(attempt context.Context) (struct{}, error) {
		n, err := query(attempt, "SELECT n FROM retry_limit_probe")
		if err != nil {
			return struct{}{}, err
		}
		read = append(read, n)
		if _, err := pool.Exec(ctx, "UPDATE retry_limit_probe SET n=n+1"); err != nil {
			return struct{}{}, err
		}
		return struct{}{}, execute(attempt, "UPDATE retry_limit_probe SET n=100")
	})
	require.ErrorIs(t, err, errors.ErrConflict)
	require.Equal(t, "40001", rdb.SQLState(err))
	require.Len(t, read, attempts)
	for i, n := range read {
		require.Equal(t, i, n, "再試行 %d で最新の値を読む", i)
	}
	var committed int
	require.NoError(t, pool.QueryRow(ctx, "SELECT n FROM retry_limit_probe").Scan(&committed))
	require.Equal(t, attempts, committed)
}
