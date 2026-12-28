package tx

import (
	"context"
	"log/slog"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
)

const cleanupTimeout = 5 * time.Second

var ErrNoIsolation = errors.Define(errors.ErrUnclassified, "分離レベルが無い")

type Isolation struct{ v pgx.TxIsoLevel }

var (
	ReadCommitted  = Isolation{pgx.ReadCommitted}
	RepeatableRead = Isolation{pgx.RepeatableRead}
	Serializable   = Isolation{pgx.Serializable}
)

type Retry struct{ sqlstate string }

var (
	NoRetry              = Retry{""}
	SerializationFailure = Retry{"40001"}
)

func NewPostgresManager(pool *pgxpool.Pool, logger *slog.Logger) *Manager {
	return &Manager{pool: pool, logger: logger}
}

func NewPostgresReadManager(pool *pgxpool.Pool, logger *slog.Logger) *ReadManager {
	return &ReadManager{pool: pool, logger: logger}
}

func (m *Manager) Run[T any](ctx context.Context, opts Options, fn func(ctx context.Context) (T, error)) (T, error) {
	return run(ctx, m.pool, m.logger, pgx.ReadWrite, opts, fn)
}

func (m *ReadManager) Read[T any](ctx context.Context, opts Options, fn func(ctx context.Context) (T, error)) (T, error) {
	return run(ctx, m.pool, m.logger, pgx.ReadOnly, opts, fn)
}

func run[T any](ctx context.Context, pool *pgxpool.Pool, logger *slog.Logger, mode pgx.TxAccessMode, opts Options, fn func(ctx context.Context) (T, error)) (T, error) {
	var zero T
	if opts.Isolation == (Isolation{}) {
		return zero, ErrNoIsolation
	}
	for attempt := 0; ; attempt++ {
		value, err := once(ctx, pool, logger, pgx.TxOptions{IsoLevel: opts.Isolation.v, AccessMode: mode}, fn)
		if err == nil {
			return value, nil
		}
		if opts.RetryOn == NoRetry || rdb.SQLState(err) != opts.RetryOn.sqlstate || attempt >= opts.MaxRetries || ctx.Err() != nil {
			return zero, err
		}
	}
}

func once[T any](ctx context.Context, pool *pgxpool.Pool, logger *slog.Logger, opts pgx.TxOptions, fn func(ctx context.Context) (T, error)) (T, error) {
	var zero T
	t, err := pool.BeginTx(ctx, opts)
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
	value, err := fn(rdb.WithExecutor(ctx, t))
	if err != nil {
		return zero, err
	}
	if ctx.Err() != nil {
		return zero, rdb.Translate(ctx, ctx.Err(), nil)
	}
	if t.Conn().IsClosed() {
		return zero, rdb.Translate(ctx, pgconn.ErrConnClosed, nil)
	}
	if err := t.Commit(ctx); err != nil {
		if opts.AccessMode == pgx.ReadWrite && !answered(err) {
			return zero, errors.ErrOutcomeUnknown
		}
		return zero, rdb.Translate(ctx, err, nil)
	}
	return value, nil
}

// answered は、要求したコミットに、サーバーが失敗と答えたかを返す。
func answered(err error) bool {
	if errors.Is(err, pgx.ErrTxCommitRollback) {
		return true
	}
	state := rdb.SQLState(err)
	return state != "" && state != "40003" && !strings.HasPrefix(state, "08") && !strings.HasPrefix(state, "57P")
}
