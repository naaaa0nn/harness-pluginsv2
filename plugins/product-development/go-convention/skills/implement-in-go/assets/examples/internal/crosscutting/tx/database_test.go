package tx_test

import (
	"context"
	"log/slog"
	"runtime"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/integrationtest"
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

func connect(t *testing.T, db integrationtest.Database, connections int32) *pgxpool.Pool {
	t.Helper()
	config, err := pgxpool.ParseConfig(db.AdminURL())
	require.NoError(t, err)
	require.Equal(t, "127.0.0.1", config.ConnConfig.Host, "使い捨てのローカル DB を使う")
	config.MaxConns = connections
	pool, err := pgxpool.NewWithConfig(t.Context(), config)
	require.NoError(t, err)
	return pool
}

// TestManagerRunDatabase は、PostgreSQLで、処理の終わり方ごとに、残る行と接続を確かめる。
func TestManagerRunDatabase(t *testing.T) {
	t.Parallel()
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
			name: "SQL のエラーを飲み込んだら、内部エラーで、行は残らない",
			description: `Given: 行を一つ書いた
When: 次の SQL の失敗を飲み込み、成功を返す
Then: 書いた人の誤りとして、内部エラー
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
Then: 内部エラー
  And: 行は残らず、次の Run が動く`,
			finish: func(ctx context.Context, table string, _ context.CancelFunc) error {
				return execute(ctx, "INSERT INTO "+table+" VALUES (1)")
			},
			wantErr: nil, wantRows: 0,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			table := "finish_" + tt.id
			pool := connect(t, db, 1)
			defer integrationtest.ClosePool(t, pool)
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
				assert.Equal(t, errors.ErrInternal, errors.KindOf(got))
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

		})
	}
}

// TestReadManagerReadDatabase は、Read の中が一つの時点を読み、書けないことを確かめる。
func TestReadManagerReadDatabase(t *testing.T) {
	t.Parallel()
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
			db := suite.NewDatabase(t)
			pool := connect(t, db, 2)
			defer integrationtest.ClosePool(t, pool)
			_, err := pool.Exec(t.Context(), "DROP TABLE IF EXISTS snapshot; CREATE TABLE snapshot (n int)")
			require.NoError(t, err)
			sut := tx.NewPostgresReadManager(pool, slog.New(slog.DiscardHandler))
			var got []int

			_, err = sut.Read(t.Context(), tx.Options{Isolation: tx.RepeatableRead}, func(ctx context.Context) (int, error) {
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

// runConcurrent は、一手目を両方が完了した後にだけ二手目を始める。
func runConcurrent(t *testing.T, run func(ctx context.Context, actor int, pause func() error) error) [2]error {
	t.Helper()
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	var workers sync.WaitGroup
	defer func() {
		cancel()
		workers.Wait()
	}()
	ready := make(chan int, 2)
	proceed := make(chan struct{})
	results := [2]chan error{make(chan error, 1), make(chan error, 1)}
	for actor := range results {
		workers.Go(func() {
			first := true
			results[actor] <- run(ctx, actor, func() error {
				if first {
					first = false
					ready <- actor
					select {
					case <-proceed:
					case <-ctx.Done():
					}
				}
				return ctx.Err()
			})
		})
	}
	for range results {
		select {
		case <-ready:
		case err := <-results[0]:
			t.Fatalf("A の一手目に着く前の応答: %v", err)
		case err := <-results[1]:
			t.Fatalf("B の一手目に着く前の応答: %v", err)
		case <-ctx.Done():
			t.Fatalf("両方の一手目: %v", ctx.Err())
		}
	}
	close(proceed)
	var failures [2]error
	for actor, result := range results {
		select {
		case failures[actor] = <-result:
		case <-ctx.Done():
			t.Fatalf("操作 %d の応答: %v", actor, ctx.Err())
		}
	}
	return failures
}

// TestManagerRunDeadlock は、逆の順に二つの行を更新する二つの Run が、両方とも成立することを確かめる。
func TestManagerRunDeadlock(t *testing.T) {
	t.Parallel()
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
			db := suite.NewDatabase(t)
			pool := connect(t, db, 2)
			defer integrationtest.ClosePool(t, pool)
			_, err := pool.Exec(t.Context(), "DROP TABLE IF EXISTS deadlock; CREATE TABLE deadlock (id int, n int); INSERT INTO deadlock VALUES (1, 0), (2, 0)")
			require.NoError(t, err)
			sut := tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler))
			update := map[int]string{1: "UPDATE deadlock SET n = n + 1 WHERE id = 1", 2: "UPDATE deadlock SET n = n + 1 WHERE id = 2"}
			failures := runConcurrent(t, func(ctx context.Context, actor int, pause func() error) error {
				_, err := sut.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (int, error) {
					if err := execute(ctx, update[actor+1]); err != nil {
						return 0, err
					}
					if err := pause(); err != nil {
						return 0, err
					}
					return 0, execute(ctx, update[2-actor])
				})
				return err
			})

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
