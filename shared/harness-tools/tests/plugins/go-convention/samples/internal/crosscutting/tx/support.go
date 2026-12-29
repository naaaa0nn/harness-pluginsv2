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
)

type Isolation struct{ v pgx.TxIsoLevel }

var (
	ReadCommitted  = Isolation{pgx.ReadCommitted}
	RepeatableRead = Isolation{pgx.RepeatableRead}
	Serializable   = Isolation{pgx.Serializable}
)

func NewPostgresManager(pool *pgxpool.Pool, logger *slog.Logger) *Manager {
	return &Manager{pool: pool, logger: logger}
}

func NewPostgresReadManager(pool *pgxpool.Pool, logger *slog.Logger) *ReadManager {
	return &ReadManager{pool: pool, logger: logger}
}

func (m *Manager) Run[T any](ctx context.Context, opts Options, fn func(ctx context.Context) (T, error)) (T, error) {
	if opts.Isolation == (Isolation{}) {
		var zero T
		return zero, ErrNoIsolation
	}
	return run(ctx, m.pool, m.logger, pgx.TxOptions{IsoLevel: opts.Isolation.v, AccessMode: pgx.ReadWrite}, fn)
}

func (m *ReadManager) Read[T any](ctx context.Context, fn func(ctx context.Context) (T, error)) (T, error) {
	return run(ctx, m.pool, m.logger, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly}, fn)
}

func run[T any](ctx context.Context, pool *pgxpool.Pool, logger *slog.Logger, opts pgx.TxOptions, fn func(ctx context.Context) (T, error)) (T, error) {
	var zero T
	if _, inside := txcontext.From(ctx); inside {
		return zero, ErrNested
	}
	for attempt := 1; ; attempt++ {
		value, err := once(ctx, pool, logger, opts, fn)
		if err == nil {
			return value, nil
		}
		if !undone(err) || ctx.Err() != nil {
			return zero, err
		}
		if attempt == attempts {
			if errors.Is(err, errors.ErrConflict) {
				return zero, err
			}
			return zero, rdb.Translate(ctx, err, nil)
		}
		logger.LogAttrs(ctx, slog.LevelInfo, "同時更新で取り消されたので、初めからやり直す", slog.Int("attempt", attempt), slog.String("sqlstate", rdb.SQLState(err)))
		if err := wait(ctx, attempt); err != nil {
			return zero, err
		}
	}
}

// undone は、同時に動いた相手のために、DB がこの試行を取り消したと答えたかを返す。
func undone(err error) bool {
	state := rdb.SQLState(err)
	return !errors.Is(err, errors.ErrOutcomeUnknown) && (state == "40001" || state == "40P01")
}

// wait は、競合した相手と同じ間合いで再びぶつからないよう、回ごとに倍へ広げた幅の中から、ばらした時間だけ待つ。
func wait(ctx context.Context, attempt int) error {
	select {
	case <-ctx.Done():
		return rdb.Translate(ctx, ctx.Err(), nil)
	case <-time.After(rand.N(min(firstWait<<(attempt-1), longestWait))):
		return nil
	}
}

func once[T any](ctx context.Context, pool *pgxpool.Pool, logger *slog.Logger, opts pgx.TxOptions, fn func(ctx context.Context) (T, error)) (T, error) {
	var zero T
	conn, err := pool.Acquire(ctx)
	if err != nil {
		return zero, rdb.Translate(ctx, err, nil)
	}
	defer conn.Release() // 終わり方を確かめるまで、接続を手放さない
	t, err := conn.BeginTx(ctx, opts)
	if err != nil {
		return zero, rdb.Translate(ctx, err, nil)
	}
	defer func() {
		cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), cleanupTimeout)
		defer cancel()
		if err := t.Rollback(cleanup); err != nil && !errors.Is(err, pgx.ErrTxClosed) && !errors.Is(err, pgconn.ErrConnClosed) {
			logger.LogAttrs(cleanup, slog.LevelWarn, "トランザクションを片付けられなかった")
		}
	}()
	value, err := fn(txcontext.With(ctx, t))
	switch status := conn.Conn().PgConn().TxStatus(); {
	case status == 'I':
		return zero, ErrEnded
	case err != nil:
		return zero, err
	case status == 'E':
		return zero, ErrRolledBack
	case opts.AccessMode == pgx.ReadOnly:
		return value, nil // 取り消しで終えるので、書けてしまっても残らない
	}
	// ここまでの失敗は、COMMIT を送る前なので、不成立が確かである。
	if ctx.Err() != nil {
		return zero, rdb.Translate(ctx, ctx.Err(), nil)
	}
	if conn.Conn().IsClosed() {
		return zero, rdb.Translate(ctx, pgconn.ErrConnClosed, nil)
	}
	switch err := t.Commit(ctx); {
	case err == nil:
		return value, nil
	case errors.Is(err, pgx.ErrTxCommitRollback):
		return zero, ErrRolledBack
	case refused(err):
		return zero, rdb.Translate(ctx, err, nil)
	default:
		return zero, errors.OutcomeUnknown(rdb.Translate(ctx, err, nil))
	}
}

// refused は、サーバーがコミットを断ったと言える証拠があるかを返す。接続を切る FATAL は、断った証拠にしない。
func refused(err error) bool {
	pgErr, ok := errors.AsType[*pgconn.PgError](err)
	return ok && pgErr.SeverityUnlocalized == "ERROR" && pgErr.Code != "40003" && pgErr.Code != "08007"
}
