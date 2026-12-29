package tx_test

import (
	"context"
	"log/slog"
	"os"
	"runtime"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
)

func execute(ctx context.Context, sql string) error {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return err
	}
	_, err = executor.Exec(ctx, sql)
	return rdb.Translate(ctx, err, nil)
}

func connect(t *testing.T, connections int32) *pgxpool.Pool {
	t.Helper()
	config, err := pgxpool.ParseConfig(os.Getenv("DSN") + "?sslmode=disable")
	require.NoError(t, err)
	config.MaxConns = connections
	pool, err := pgxpool.NewWithConfig(t.Context(), config)
	require.NoError(t, err)
	return pool
}

// TestManagerRunDatabase は、DSN の指す PostgreSQL（手元の一時の DB）で、処理の終わり方ごとに、残る行と接続を確かめる。
func TestManagerRunDatabase(t *testing.T) {
	t.Parallel()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	tests := []struct {
		id          string
		name        string
		description string
		finish      func(ctx context.Context, table string, cancel context.CancelFunc) error
		wantErr     error // 処理が戻らない終わり方では nil
		wantRows    int
	}{
		{
			id:   "c63e01",
			name: "SQL のエラーを飲み込んだら、分類不能で、行は残らない",
			description: `Given: 行を一つ書いた
When: 次の SQL の失敗を飲み込み、成功を返す
Then: 書いた人の誤りとして、分類不能
  And: 行は残らず、次の Run が動く`,
			finish: func(ctx context.Context, table string, _ context.CancelFunc) error {
				_ = execute(ctx, "INSERT INTO "+table+" SELECT 1/0") //nolint:errcheck // 飲み込む誤りを起こす
				return nil
			},
			wantErr: tx.ErrRolledBack, wantRows: 0,
		},
		{
			id:   "c63e02",
			name: "panic しても、行も接続も残らない",
			description: `Given: 行を一つ書いた
When: 処理が panic する
Then: 行は残らず、次の Run が動く`,
			finish:  func(context.Context, string, context.CancelFunc) error { panic("処理の中の panic") },
			wantErr: nil, wantRows: 0,
		},
		{
			id:   "c63e03",
			name: "Goexit しても、行も接続も残らない",
			description: `Given: 行を一つ書いた
When: 処理が runtime.Goexit で終わる
Then: 行は残らず、次の Run が動く`,
			finish: func(context.Context, string, context.CancelFunc) error {
				runtime.Goexit()
				return nil
			},
			wantErr: nil, wantRows: 0,
		},
		{
			id:   "c63e04",
			name: "中断しても、取り消して、同じ接続を返す",
			description: `Given: 行を一つ書いた
When: 処理の中で中断する
Then: 中断が返る
  And: 行は残らず、次の Run が同じ接続で動く`,
			finish: func(ctx context.Context, _ string, cancel context.CancelFunc) error {
				cancel()
				return ctx.Err()
			},
			wantErr: context.Canceled, wantRows: 0,
		},
		{
			id:   "c63e05",
			name: "コミットで制約に反したら、成否は確かで、行は残らない",
			description: `Given: コミットの時に確かめる一意制約がある
When: 同じ値を書いてコミットする
Then: 分類不能
  And: 行は残らず、次の Run が動く`,
			finish: func(ctx context.Context, table string, _ context.CancelFunc) error {
				return execute(ctx, "INSERT INTO "+table+" VALUES (1)")
			},
			wantErr: nil, wantRows: 0,
		},
		{
			id:   "c63e08",
			name: "処理が SQL で取り消してから成功を返しても、成立と答えない",
			description: `Given: 行を一つ書いた
When: 処理が ROLLBACK を出し、成功を返す
Then: 処理が終わらせたので、成否が不明
  And: 行は残らない`,
			finish:  func(ctx context.Context, _ string, _ context.CancelFunc) error { return execute(ctx, "ROLLBACK") },
			wantErr: tx.ErrEnded, wantRows: 0,
		},
		{
			id:   "c63e09",
			name: "処理が SQL でコミットしてから失敗を返しても、不成立と答えない",
			description: `Given: 行を一つ書いた
When: 処理が COMMIT を出し、失敗を返す
Then: 処理が終わらせたので、成否が不明
  And: 行は残っている`,
			finish: func(ctx context.Context, _ string, _ context.CancelFunc) error {
				if err := execute(ctx, "COMMIT"); err != nil {
					return err
				}
				return errors.ErrConflict
			},
			wantErr: tx.ErrEnded, wantRows: 1,
		},
		{
			id:   "c63e0a",
			name: "処理が pgx.Tx に戻してコミットしても、成否が不明",
			description: `Given: 行を一つ書いた
When: 処理が Executor を pgx.Tx に戻してコミットし、成功を返す
Then: 処理が終わらせたので、成否が不明
  And: 行は残っている`,
			finish: func(ctx context.Context, _ string, _ context.CancelFunc) error {
				executor, err := rdb.ExecutorFromContext(ctx)
				if err != nil {
					return err
				}
				return executor.(pgx.Tx).Commit(ctx) //nolint:forcetypeassert // 戻す誤りを起こす
			},
			wantErr: tx.ErrEnded, wantRows: 1,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			table := "finish_" + tt.id
			pool := connect(t, 1)
			_, err := pool.Exec(t.Context(), "DROP TABLE IF EXISTS "+table+"; CREATE TABLE "+table+" (n int UNIQUE DEFERRABLE INITIALLY DEFERRED)")
			require.NoError(t, err)
			opened := pool.Stat().NewConnsCount()
			sut := tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler))
			opts := tx.Options{Isolation: tx.ReadCommitted}
			ctx, cancel := context.WithCancel(t.Context())
			defer cancel()

			var got error
			var value int
			var wait sync.WaitGroup
			wait.Go(func() {
				defer func() { _ = recover() }() //nolint:errcheck // panic した後を確かめる
				value, got = sut.Run(ctx, opts, func(ctx context.Context) (int, error) {
					if err := execute(ctx, "INSERT INTO "+table+" VALUES (1)"); err != nil {
						return 0, err
					}
					return 7, tt.finish(ctx, table, cancel)
				})
			})
			wait.Wait()

			if tt.id == "c63e05" {
				assert.Equal(t, "23505", rdb.SQLState(got))
				assert.Equal(t, errors.ErrUnclassified, errors.Category(got))
			} else {
				require.ErrorIs(t, got, tt.wantErr)
			}
			assert.Zero(t, value)
			next, stop := context.WithTimeout(t.Context(), 5*time.Second) // 接続が漏れていれば、ここで期限が切れる
			defer stop()
			rows, err := sut.Run(next, opts, func(ctx context.Context) (int, error) {
				executor, err := rdb.ExecutorFromContext(ctx)
				if err != nil {
					return 0, err
				}
				var rows int
				err = executor.QueryRow(ctx, "SELECT count(*) FROM "+table).Scan(&rows)
				return rows, err
			})
			require.NoError(t, err)
			assert.Equal(t, tt.wantRows, rows)
			assert.Equal(t, opened, pool.Stat().NewConnsCount())
			pool.Close() // 漏れた接続があると戻らないので、defer にしない
		})
	}
}

// TestReadManagerReadDatabase は、Read の中が一つの時点を読み、書けないことを確かめる。
func TestReadManagerReadDatabase(t *testing.T) {
	t.Parallel()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	tests := []struct {
		id           string
		name         string
		description  string
		wantRows     []int
		wantSQLState string
	}{
		{
			id:   "c63e07",
			name: "途中でほかの人が書いても同じ時点を読み、自分は書けない",
			description: `Given: Read の中で件数を読んだ
When: ほかの接続が行を足した後に、もう一度読み、行を足そうとする
Then: 二度とも同じ件数である
  And: 書き込みは、読み取り専用として拒まれる`,
			wantRows: []int{0, 0}, wantSQLState: "25006",
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			pool := connect(t, 2)
			defer pool.Close()
			_, err := pool.Exec(t.Context(), "DROP TABLE IF EXISTS snapshot; CREATE TABLE snapshot (n int)")
			require.NoError(t, err)
			sut := tx.NewPostgresReadManager(pool, slog.New(slog.DiscardHandler))
			var got []int

			_, err = sut.Read(t.Context(), func(ctx context.Context) (int, error) {
				executor, err := rdb.ExecutorFromContext(ctx)
				if err != nil {
					return 0, err
				}
				for range 2 {
					var rows int
					if err := executor.QueryRow(ctx, "SELECT count(*) FROM snapshot").Scan(&rows); err != nil {
						return 0, err
					}
					got = append(got, rows)
					if _, err := pool.Exec(ctx, "INSERT INTO snapshot VALUES (1)"); err != nil { // ほかの人の書き込み
						return 0, err
					}
				}
				return 0, execute(ctx, "INSERT INTO snapshot VALUES (1)")
			})

			assert.Equal(t, tt.wantRows, got)
			assert.Equal(t, tt.wantSQLState, rdb.SQLState(err))
		})
	}
}

// TestReadManagerReadRollback は、書けるロールで組み立てても、Read の後に行が残らないことを確かめる。
func TestReadManagerReadRollback(t *testing.T) {
	t.Parallel()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	tests := []struct {
		id          string
		name        string
		description string
		last        string
		want        int
		wantErr     error
	}{
		{
			id:   "c63e0b",
			name: "読み取り専用を外して書いても、行は残らない",
			description: `Given: Read の中で読み取り専用を外し、行を足した
When: 成功を返す
Then: 読んだ値が返る
  And: 行は残らない`,
			last: "SELECT 1", want: 7, wantErr: nil,
		},
		{
			id:   "c63e0c",
			name: "SQL の失敗を飲み込んだら、読めたと答えない",
			description: `Given: Read の中で読み取り専用を外し、行を足した
When: 次の SQL の失敗を飲み込み、成功を返す
Then: 書いた人の誤りとして、分類不能
  And: 行は残らない`,
			last: "SELECT 1/0", want: 0, wantErr: tx.ErrRolledBack,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			table := "read_" + tt.id
			pool := connect(t, 1)
			defer pool.Close()
			_, err := pool.Exec(t.Context(), "DROP TABLE IF EXISTS "+table+"; CREATE TABLE "+table+" (n int)")
			require.NoError(t, err)
			sut := tx.NewPostgresReadManager(pool, slog.New(slog.DiscardHandler))

			got, err := sut.Read(t.Context(), func(ctx context.Context) (int, error) {
				for _, sql := range []string{"SET TRANSACTION READ WRITE", "INSERT INTO " + table + " VALUES (1)"} {
					if err := execute(ctx, sql); err != nil {
						return 0, err
					}
				}
				_ = execute(ctx, tt.last) //nolint:errcheck // 飲み込む誤りを起こす
				return 7, nil
			})

			require.ErrorIs(t, err, tt.wantErr)
			assert.Equal(t, tt.want, got)
			var rows int
			require.NoError(t, pool.QueryRow(t.Context(), "SELECT count(*) FROM "+table).Scan(&rows))
			assert.Zero(t, rows)
		})
	}
}

// TestManagerRunDeadlock は、逆の順に二つの行を更新する二つの Run が、両方とも成立することを確かめる。
func TestManagerRunDeadlock(t *testing.T) {
	t.Parallel()
	require.NotEmpty(t, os.Getenv("DSN"), "DSN に、手元の一時の DB を指定する")
	tests := []struct {
		id          string
		name        string
		description string
		want        []int
	}{
		{
			id:   "c63e06",
			name: "デッドロックで負けた側が、初めからやり直して成立する",
			description: `Given: 二つの Run が、別の行をロックしている
When: 互いに相手の行を更新する
Then: どちらも成立する`,
			want: []int{2, 2},
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			pool := connect(t, 2)
			defer pool.Close()
			_, err := pool.Exec(t.Context(), "DROP TABLE IF EXISTS deadlock; CREATE TABLE deadlock (id int, n int); INSERT INTO deadlock VALUES (1, 0), (2, 0)")
			require.NoError(t, err)
			sut := tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler))
			update := map[int]string{1: "UPDATE deadlock SET n = n + 1 WHERE id = 1", 2: "UPDATE deadlock SET n = n + 1 WHERE id = 2"}
			var locked, wait sync.WaitGroup
			locked.Add(2)
			failures := make([]error, 2)

			for i := range 2 {
				wait.Go(func() {
					first := true
					_, failures[i] = sut.Run(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (int, error) {
						if err := execute(ctx, update[i+1]); err != nil {
							return 0, err
						}
						if first {
							first = false
							locked.Done()
							locked.Wait()
						}
						return 0, execute(ctx, update[2-i])
					})
				})
			}
			wait.Wait()

			require.NoError(t, failures[0])
			require.NoError(t, failures[1])
			rows, err := pool.Query(t.Context(), "SELECT n FROM deadlock ORDER BY id")
			require.NoError(t, err)
			got, err := pgx.CollectRows(rows, pgx.RowTo[int])
			require.NoError(t, err)
			assert.Equal(t, tt.want, got)
		})
	}
}
