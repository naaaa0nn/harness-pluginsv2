// Package integrationtest は、テストが使う DB を渡す。
package integrationtest

import (
	"context"
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"sync"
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
	origin origin
	fresh  bool // 使い回さず、毎回複製する

	mu   sync.Mutex
	idle []string
	next int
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
	origin, err := migrate(ctx, server.AdminURL(template))
	if err != nil {
		return 1, err
	}
	if _, err := admin.Exec(ctx, "ALTER DATABASE "+template+" ALLOW_CONNECTIONS false"); err != nil {
		return 1, err
	}
	ready(&Suite{server: server, admin: admin, origin: origin, fresh: os.Getenv("TEST_DB_FRESH") != ""})
	return m.Run(), nil
}

func ping(ctx context.Context, url string) (err error) {
	conn, err := pgx.Connect(ctx, url)
	if err != nil {
		return err
	}
	return conn.Close(ctx)
}

func migrate(ctx context.Context, url string) (origin, error) {
	pool, err := rdb.NewPool(ctx, url)
	if err != nil {
		return origin{}, err
	}
	defer pool.Close() // 複製元に接続が残ると CREATE DATABASE が失敗する
	root, err := moduleRoot()
	if err != nil {
		return origin{}, err
	}
	paths, err := filepath.Glob(filepath.Join(root, "db/migrations/*.sql"))
	if err != nil {
		return origin{}, err
	}
	if len(paths) == 0 {
		return origin{}, fmt.Errorf("%s にマイグレーションが無い", root)
	}
	for _, path := range paths {
		sql, err := os.ReadFile(path)
		if err != nil {
			return origin{}, err
		}
		if _, err := pool.Exec(ctx, string(sql)); err != nil {
			return origin{}, fmt.Errorf("%s: %w", path, err)
		}
	}
	return readOrigin(ctx, pool)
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

// NewDatabase は、マイグレーションを終えた直後と同じ状態の DB を、このテストだけに渡す。
// 前のテストが返した DB を元に戻して使う。元に戻ったと確かめられなければ、捨てて複製する。
func (s *Suite) NewDatabase(t *testing.T) Database {
	t.Helper()
	ctx := t.Context()
	for {
		name, used := s.take()
		if !used {
			_, err := s.admin.Exec(ctx, "CREATE DATABASE "+name+" TEMPLATE "+template+" STRATEGY file_copy")
			require.NoError(t, err)
		}
		db := s.open(t, name)
		if used {
			if err := s.origin.restore(ctx, db.Reader); err != nil {
				t.Logf("%s を使い回さずに捨てる: %v", name, err)
				ClosePool(t, db.app)
				ClosePool(t, db.Reader)
				s.drop(t, name)
				continue
			}
		}
		t.Cleanup(func() {
			ClosePool(t, db.app)
			ClosePool(t, db.Reader)
			if s.fresh || t.Failed() {
				s.drop(t, name)
				return
			}
			s.mu.Lock()
			defer s.mu.Unlock()
			s.idle = append(s.idle, name)
		})
		return db
	}
}

// take は、返された DB があればその名前を、無ければ新しい名前を返す。空くのは待たない。
func (s *Suite) take() (name string, used bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if last := len(s.idle) - 1; last >= 0 {
		name, s.idle = s.idle[last], s.idle[:last]
		return name, true
	}
	s.next++
	return fmt.Sprintf("test_%d", s.next), false
}

func (s *Suite) open(t *testing.T, name string) Database {
	t.Helper()
	limit := fmt.Sprintf("&pool_max_conns=%d", poolSize)
	reader, err := rdb.NewPool(t.Context(), s.server.AdminURL(name)+limit)
	require.NoError(t, err)
	app, err := rdb.NewPool(t.Context(), s.server.URL(name, appRole, appPassword)+limit)
	require.NoError(t, err)
	return Database{app: app, Reader: reader, adminURL: s.server.AdminURL(name)}
}

// drop は、閉じ忘れたトランザクションが残っていても消す。
func (s *Suite) drop(t *testing.T, name string) {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	_, err := s.admin.Exec(ctx, "DROP DATABASE "+name+" WITH (FORCE)")
	assert.NoError(t, err)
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
