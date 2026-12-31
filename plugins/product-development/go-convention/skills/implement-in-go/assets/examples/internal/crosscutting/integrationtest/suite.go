// Package integrationtest は、テストが使う DB を渡す。
package integrationtest

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/dockertest"
	"example.com/library/internal/crosscutting/rdb"
)

const (
	appRole     = "library_app" // 本番と同じ権限のロール
	appPassword = "sample"      // このテストの DB だけで使う
)

// Database は、アプリのロールでつなぐ DB である。テストの対象に渡す。
type Database struct{ pool *pgxpool.Pool }

func (d Database) Client() *pgxpool.Pool { return d.pool }

// Suite は、一つの package のテストが使う DB である。
type Suite struct {
	Database Database
	Reader   *pgxpool.Pool // テストの対象とは別の接続。前提の準備と、コミットした結果の確認に使う
	AdminURL string        // 接続の設定を変えて試すテストが使う
}

// Main は、DB を起動してから package のテストを走らせ、終了コードを返す。TestMain から一度だけ呼ぶ。
func Main(m *testing.M, ready func(Suite)) int {
	code, err := run(context.Background(), m, ready)
	if err != nil {
		fmt.Fprintln(os.Stderr, "テスト用の DB を使えない:", err)
		return 1
	}
	return code
}

func run(ctx context.Context, m *testing.M, ready func(Suite)) (code int, err error) {
	server, err := dockertest.StartPostgres(ctx, ping)
	if err != nil {
		return 1, err
	}
	defer func() {
		if stopErr := server.Stop(ctx); err == nil {
			err = stopErr
		}
	}()
	admin, err := rdb.NewPool(ctx, server.AdminURL())
	if err != nil {
		return 1, err
	}
	defer admin.Close()
	if err := migrate(ctx, admin); err != nil {
		return 1, err
	}
	app, err := rdb.NewPool(ctx, server.URL(appRole, appPassword))
	if err != nil {
		return 1, err
	}
	defer app.Close()
	ready(Suite{Database: Database{pool: app}, Reader: admin, AdminURL: server.AdminURL()})
	return m.Run(), nil
}

func ping(ctx context.Context, url string) (err error) {
	conn, err := pgx.Connect(ctx, url)
	if err != nil {
		return err
	}
	return conn.Close(ctx)
}

// migrate は、ロールを作り、マイグレーションを初めから適用する。
func migrate(ctx context.Context, admin *pgxpool.Pool) error {
	if _, err := admin.Exec(ctx, "CREATE ROLE "+appRole+" LOGIN PASSWORD '"+appPassword+"'"); err != nil {
		return err
	}
	root, err := moduleRoot()
	if err != nil {
		return err
	}
	paths, err := filepath.Glob(filepath.Join(root, "db/migrations/*.sql"))
	if err != nil {
		return err
	}
	if len(paths) == 0 {
		return fmt.Errorf("%s にマイグレーションが無い", root)
	}
	for _, path := range paths {
		sql, err := os.ReadFile(path)
		if err != nil {
			return err
		}
		if _, err := admin.Exec(ctx, string(sql)); err != nil {
			return fmt.Errorf("%s: %w", path, err)
		}
	}
	return nil
}

func moduleRoot() (string, error) {
	dir, err := os.Getwd()
	for err == nil {
		if _, statErr := os.Stat(filepath.Join(dir, "go.mod")); statErr == nil {
			return dir, nil
		}
		if parent := filepath.Dir(dir); parent != dir {
			dir = parent
			continue
		}
		err = fmt.Errorf("go.mod が無い")
	}
	return "", err
}

// Run は、行のあるテーブルを空にする。各サブテストの前に呼ぶ。
func (s Suite) Run(t *testing.T) {
	t.Helper()
	ctx := t.Context()
	rows, err := s.Reader.Query(ctx, "SELECT tablename::text FROM pg_tables WHERE schemaname = 'public'")
	require.NoError(t, err)
	names, err := pgx.CollectRows(rows, pgx.RowTo[string])
	require.NoError(t, err)
	var filled []string
	for _, name := range names {
		table := pgx.Identifier{name}.Sanitize()
		var exists bool
		require.NoError(t, s.Reader.QueryRow(ctx, "SELECT EXISTS (SELECT 1 FROM "+table+")").Scan(&exists))
		if exists {
			filled = append(filled, table)
		}
	}
	if len(filled) == 0 {
		return
	}
	// 閉じ忘れたトランザクションがあれば、待ち続けずに失敗する。
	_, err = s.Reader.Exec(ctx, "BEGIN; SET LOCAL lock_timeout = '5s'; TRUNCATE "+strings.Join(filled, ", ")+" RESTART IDENTITY CASCADE; COMMIT")
	require.NoError(t, err)
}
