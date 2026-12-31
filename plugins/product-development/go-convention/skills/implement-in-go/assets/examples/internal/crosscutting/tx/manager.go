package tx

import (
	"context"
	"log/slog"
	"math/rand/v2"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/internal/txcontext"
	"example.com/library/internal/crosscutting/rdb"
)

const (
	cleanupTimeout = 5 * time.Second
	attempts       = 10
	firstWait      = 10 * time.Millisecond
	longestWait    = time.Second
	readWrite      = "read write"
	readOnly       = "read only"
	// mark は、始める文と一度に置く SAVEPOINT である。その中では、PostgreSQL が分離レベルと READ ONLY の変更を拒む。
	mark = "tx_manager_fn"
)

type Isolation struct {
	sql    string
	refuse refuser
}

// refuser は、fn の失敗を、どう確かめてから返すかである。直列化を足す時は、コミットで確かめてから返す実装を加える。
//
//sumtype:decl
type refuser interface {
	confirm(ctx context.Context, conn *pgxpool.Conn, logger *slog.Logger, cause error) error
}

// asIs は、確かめずに返す。
type asIs struct{}

func (asIs) confirm(_ context.Context, _ *pgxpool.Conn, _ *slog.Logger, cause error) error {
	return cause
}

var (
	ReadCommitted  = Isolation{"read committed", asIs{}}
	RepeatableRead = Isolation{"repeatable read", asIs{}}
)

type mode struct {
	level  Isolation
	access string
	simple bool
}

// simple は、一度に何文も送れる単純プロトコルが、pool の既定かを返す。設定を複製するので、組み立てる時に一度だけ見る。
func simple(pool *pgxpool.Pool) bool {
	return pool.Config().ConnConfig.DefaultQueryExecMode == pgx.QueryExecModeSimpleProtocol
}

func NewPostgresManager(pool *pgxpool.Pool, logger *slog.Logger) *Manager {
	return &Manager{pool: pool, logger: logger, simple: simple(pool)}
}

func NewPostgresReadManager(pool *pgxpool.Pool, logger *slog.Logger) *ReadManager {
	return &ReadManager{pool: pool, logger: logger, simple: simple(pool)}
}

func (m *Manager) Run[T any](ctx context.Context, opts Options, fn func(ctx context.Context) (T, error)) (T, error) {
	return run(ctx, m.pool, m.logger, mode{level: opts.Isolation, access: readWrite, simple: m.simple}, fn)
}

func (m *ReadManager) Read[T any](ctx context.Context, opts Options, fn func(ctx context.Context) (T, error)) (T, error) {
	return run(ctx, m.pool, m.logger, mode{level: opts.Isolation, access: readOnly, simple: m.simple}, fn)
}

func run[T any](ctx context.Context, pool *pgxpool.Pool, logger *slog.Logger, how mode, fn func(ctx context.Context) (T, error)) (T, error) {
	var zero T
	if _, inside := txcontext.From(ctx); inside {
		return zero, ErrNested
	}
	if how.level.sql == "" {
		return zero, ErrNoIsolation
	}
	if how.simple {
		return zero, ErrControl
	}
	for attempt := 1; ; attempt++ {
		value, err := once(ctx, pool, logger, how, fn)
		if !undone(err) || attempt == attempts {
			return value, err
		}
		logger.LogAttrs(ctx, slog.LevelInfo, "同時更新で取り消されたので、初めからやり直す", slog.Int("attempt", attempt), slog.String("sqlstate", rdb.SQLState(err)))
		select {
		case <-ctx.Done():
			return zero, ctx.Err()
		case <-time.After(rand.N(min(firstWait<<(attempt-1), longestWait))): // ばらして待ち、同じ相手と再びぶつからない
		}
	}
}

// undone は、同時に動いた相手のために、DB がこの試行を取り消したと答えたかを返す。
func undone(err error) bool {
	state := rdb.SQLState(err)
	return !errors.Is(err, errors.ErrOutcomeUnknown) && (state == "40001" || state == "40P01")
}

func once[T any](ctx context.Context, pool *pgxpool.Pool, logger *slog.Logger, how mode, fn func(ctx context.Context) (T, error)) (T, error) {
	var zero T
	conn, err := pool.Acquire(ctx)
	if err != nil {
		return zero, rdb.Translate(ctx, err, nil)
	}
	defer conn.Release() // 終わり方を確かめるまで、接続を手放さない
	server := conn.Conn().PgConn()
	defer func() {
		if !server.IsClosed() && server.TxStatus() != 'I' && finish(ctx, conn, "rollback") != nil {
			logger.LogAttrs(ctx, slog.LevelWarn, "トランザクションを片付けられなかった") // pool が接続を捨てる
		}
	}()
	// 書かない性質は接続の既定で決まるので、選ばせない NOT DEFERRABLE も書く。
	if _, err := conn.Exec(ctx, "begin isolation level "+how.level.sql+" "+how.access+" not deferrable; savepoint "+mark); err != nil {
		return zero, rdb.Translate(ctx, err, nil)
	}
	g := &guard{conn: conn.Conn(), level: how.level.sql, stop: nil}
	defer func() { g.stop = ErrFinished }() // fn が持ち出しても、次の人のトランザクションに書かせない
	value, err := fn(txcontext.With(ctx, g))
	if (undone(g.stop) || errors.Is(g.stop, ErrControl)) && !errors.Is(err, errors.ErrOutcomeUnknown) {
		err = rdb.Translate(ctx, g.stop, nil)
	}
	switch { // COMMIT を送る前なので、どれも不成立が確かである
	case errors.Is(err, errors.ErrOutcomeUnknown):
		return zero, err
	case server.IsBusy():
		return zero, ErrResultOpen
	case err != nil:
		return zero, how.level.refuse.confirm(ctx, conn, logger, err)
	case ctx.Err() != nil:
		return zero, ctx.Err()
	case g.stop != nil:
		return zero, ErrRolledBack
	}
	switch _, err := conn.Exec(ctx, "release savepoint "+mark+"; commit"); {
	case err == nil:
		return value, nil
	case refused(err), how.access == readOnly: // 読むだけなら何も変えないので、成否の不明は無い
		return zero, rdb.Translate(ctx, err, nil)
	default:
		return zero, errors.OutcomeUnknown(rdb.Translate(ctx, err, nil))
	}
}

// finish は、呼び手の中断から切り離して、短い期限で終わらせる。
func finish(ctx context.Context, conn *pgxpool.Conn, sql string) error {
	detached, cancel := context.WithTimeout(context.WithoutCancel(ctx), cleanupTimeout)
	defer cancel()
	_, err := conn.Exec(detached, sql)
	return err
}

// refused は、サーバーがコミットを断ったと言える証拠があるかを返す。接続を切る FATAL は、断った証拠にしない。
func refused(err error) bool {
	pgErr, ok := errors.AsType[*pgconn.PgError](err)
	return ok && pgErr.SeverityUnlocalized == "ERROR" && pgErr.Code != "40003" && pgErr.Code != "08007"
}
