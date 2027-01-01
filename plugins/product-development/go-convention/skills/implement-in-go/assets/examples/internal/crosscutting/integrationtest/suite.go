// Package integrationtest は、テストが使う DB を渡す。
package integrationtest

import (
	"context"
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/dockertest"
	"example.com/library/internal/crosscutting/rdb"
)

const (
	appRole     = "library_app" // 本番と同じ権限のロール
	appPassword = "sample"      // このテストの DB だけで使う
	template    = "test_template"
	poolSize    = 4
)

// Database は、一つのテストが使う DB である。
type Database struct {
	app      *pgxpool.Pool
	Reader   *pgxpool.Pool // 前提の準備と、別の接続から確定した結果を読むために使う
	adminURL string
}

func (d Database) Client() *pgxpool.Pool { return d.app }

func (d Database) AdminURL() string { return d.adminURL }

// Suite は、一つの package のテストに DB を渡す。
type Suite struct {
	server *dockertest.Postgres
	admin  *pgxpool.Pool
	next   atomic.Int64
}

// Main は、TestMain から一度だけ呼ぶ。
func Main(m *testing.M, ready func(*Suite)) int {
	flag.Parse()
	parallel, err := strconv.Atoi(flag.Lookup("test.parallel").Value.String())
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	// 各ケースのアプリ用・観測用の pool と、管理接続や接続の入れ替えに必要な余裕を取る。
	maxConnections := max(100, 2*poolSize*parallel+20)
	code, err := run(context.Background(), m, ready, maxConnections)
	if err != nil {
		fmt.Fprintln(os.Stderr, "テスト用の DB を使えない:", err)
		return 1
	}
	return code
}

func run(ctx context.Context, m *testing.M, ready func(*Suite), maxConnections int) (code int, err error) {
	server, err := dockertest.StartPostgres(ctx, maxConnections, ping)
	if err != nil {
		return 1, err
	}
	defer func() {
		if stopErr := server.Stop(ctx); err == nil {
			err = stopErr
		}
	}()
	admin, err := rdb.NewPool(ctx, server.AdminURL("postgres"))
	if err != nil {
		return 1, err
	}
	defer admin.Close()
	if _, err := admin.Exec(ctx, "CREATE ROLE "+appRole+" LOGIN PASSWORD '"+appPassword+"'"); err != nil {
		return 1, err
	}
	if _, err := admin.Exec(ctx, "CREATE DATABASE "+template+" TEMPLATE template0"); err != nil {
		return 1, err
	}
	if err := migrate(ctx, server.AdminURL(template)); err != nil {
		return 1, err
	}
	if _, err := admin.Exec(ctx, "ALTER DATABASE "+template+" ALLOW_CONNECTIONS false"); err != nil {
		return 1, err
	}
	ready(&Suite{server: server, admin: admin})
	return m.Run(), nil
}

func ping(ctx context.Context, url string) (err error) {
	conn, err := pgx.Connect(ctx, url)
	if err != nil {
		return err
	}
	return conn.Close(ctx)
}

func migrate(ctx context.Context, url string) error {
	pool, err := rdb.NewPool(ctx, url)
	if err != nil {
		return err
	}
	defer pool.Close() // 複製元に接続が残ると CREATE DATABASE が失敗する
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
		if _, err := pool.Exec(ctx, string(sql)); err != nil {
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

// NewDatabase は、マイグレーションを終えた DB を複製し、このテストだけに渡す。テストが終われば消す。
func (s *Suite) NewDatabase(t *testing.T) Database {
	t.Helper()
	ctx := t.Context()
	name := fmt.Sprintf("test_%d", s.next.Add(1))
	_, err := s.admin.Exec(ctx, "CREATE DATABASE "+name+" TEMPLATE "+template)
	require.NoError(t, err)
	db := Database{adminURL: s.server.AdminURL(name)}
	t.Cleanup(func() {
		ClosePool(t, db.app)
		ClosePool(t, db.Reader)
		// 閉じ忘れたトランザクションが残っていても消す。
		ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
		defer cancel()
		_, err := s.admin.Exec(ctx, "DROP DATABASE "+name+" WITH (FORCE)")
		assert.NoError(t, err)
	})

	poolParam := fmt.Sprintf("&pool_max_conns=%d", poolSize)
	db.Reader, err = rdb.NewPool(ctx, db.adminURL+poolParam)
	require.NoError(t, err)
	db.app, err = rdb.NewPool(ctx, s.server.URL(name, appRole, appPassword)+poolParam)
	require.NoError(t, err)
	return db
}

// ClosePool は、接続が全部返るのを期限つきで待って閉じる。返し忘れがあれば、止まり続けずに失敗する。
// 切れた接続は pool が裏で片付けるので、残っている数を一度見るだけでは、返し忘れと区別できない。
func ClosePool(t *testing.T, pool *pgxpool.Pool) {
	t.Helper()
	if pool == nil {
		return
	}
	closed := make(chan struct{})
	go func() {
		pool.Close()
		close(closed)
	}()
	select {
	case <-closed:
	case <-time.After(10 * time.Second):
		t.Errorf("pool に返していない接続が %d 本ある", pool.Stat().AcquiredConns())
	}
}
