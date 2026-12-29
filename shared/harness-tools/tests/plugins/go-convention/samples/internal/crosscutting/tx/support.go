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

type Isolation struct{ sql string }

var (
	ReadCommitted  = Isolation{"read committed"}
	RepeatableRead = Isolation{"repeatable read"}
	Serializable   = Isolation{"serializable"}
)

// mark は、始める文と一度に置く SAVEPOINT である。
// その中では、PostgreSQL が分離レベルと READ ONLY の変更を拒む。fn がトランザクションを終わらせると、AND CHAIN で次を始めていても消える。
const (
	mark    = "tx_manager_fn"
	keep    = "release savepoint " + mark + "; commit"
	discard = "rollback to savepoint " + mark + "; commit" // 書いたものだけを消し、読んだものは直列化の検査に通す
)

// mode は、始め方と、終わり方の扱いを変える性質である。
type mode struct {
	begin        string
	readOnly     bool
	serializable bool
}

var (
	reading             = mode{begin: "begin isolation level repeatable read read only; savepoint " + mark, readOnly: true, serializable: false}
	readingSerializable = mode{begin: "begin isolation level serializable read only; savepoint " + mark, readOnly: true, serializable: true}
)

func writing(level Isolation) mode {
	return mode{begin: "begin isolation level " + level.sql + " read write; savepoint " + mark, readOnly: false, serializable: level == Serializable}
}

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
	return run(ctx, m.pool, m.logger, writing(opts.Isolation), fn)
}

func (m *ReadManager) Read[T any](ctx context.Context, fn func(ctx context.Context) (T, error)) (T, error) {
	return run(ctx, m.pool, m.logger, reading, fn)
}

func (m *ReadManager) ReadSerializable[T any](ctx context.Context, fn func(ctx context.Context) (T, error)) (T, error) {
	return run(ctx, m.pool, m.logger, readingSerializable, fn)
}

func run[T any](ctx context.Context, pool *pgxpool.Pool, logger *slog.Logger, how mode, fn func(ctx context.Context) (T, error)) (T, error) {
	var zero T
	if _, inside := txcontext.From(ctx); inside {
		return zero, ErrNested
	}
	for attempt := 1; ; attempt++ {
		value, err := once(ctx, pool, logger, how, fn)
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

func once[T any](ctx context.Context, pool *pgxpool.Pool, logger *slog.Logger, how mode, fn func(ctx context.Context) (T, error)) (T, error) {
	var zero T
	conn, err := pool.Acquire(ctx)
	if err != nil {
		return zero, rdb.Translate(ctx, err, nil)
	}
	defer conn.Release() // 終わり方を確かめるまで、接続を手放さない
	t, err := conn.BeginTx(ctx, pgx.TxOptions{BeginQuery: how.begin, CommitQuery: keep})
	if err != nil {
		return zero, rdb.Translate(ctx, err, nil)
	}
	defer func() {
		if conn.Conn().PgConn().TxStatus() == 'I' {
			return // 終わっている。pgx は reject が終わらせたことを知らないので、呼ぶと ROLLBACK を送る
		}
		cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), cleanupTimeout)
		defer cancel()
		if err := t.Rollback(cleanup); err != nil && !errors.Is(err, pgx.ErrTxClosed) && !errors.Is(err, pgconn.ErrConnClosed) {
			logger.LogAttrs(cleanup, slog.LevelWarn, "トランザクションを片付けられなかった")
		}
	}()
	g := &guard{inner: t, serializable: how.serializable, lost: nil}
	value, err := fn(txcontext.With(ctx, g))
	if g.lost != nil {
		err = g.lost
	}
	switch status := conn.Conn().PgConn().TxStatus(); {
	case status == 'I':
		return zero, ErrEnded
	case err != nil:
		return zero, reject(ctx, conn, logger, how, err)
	case status == 'E':
		return zero, ErrRolledBack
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
	case replaced(err):
		return zero, ErrEnded
	case refused(err), how.readOnly: // 何も変えないので、成否の不明は無い
		return zero, rdb.Translate(ctx, err, nil)
	default:
		return zero, errors.OutcomeUnknown(rdb.Translate(ctx, err, nil))
	}
}

// reject は、fn の書き込みを消してコミットし、fn の失敗を返す。
// SERIALIZABLE で読んで決めた拒否は、コミットが通るまで正しいと言えない。確かめられなければ、拒否の代わりにその失敗を返す。
func reject(ctx context.Context, conn *pgxpool.Conn, logger *slog.Logger, how mode, cause error) error {
	check, cancel := context.WithTimeout(context.WithoutCancel(ctx), cleanupTimeout)
	defer cancel()
	_, err := conn.Exec(check, discard)
	switch {
	case replaced(err):
		return ErrEnded
	case err == nil, !how.serializable, undone(cause):
		return cause
	case !undone(err) && ctx.Err() == nil:
		logger.LogAttrs(check, slog.LevelWarn, "処理の失敗を、コミットで確かめられなかった", slog.String("reason", errors.Reasons(cause)[0].Reason()))
	}
	return rdb.Translate(ctx, err, nil)
}

// replaced は、SAVEPOINT が消えていたか、つまり fn が自分でトランザクションを終わらせて次を始めたかを返す。
func replaced(err error) bool { return rdb.SQLState(err) == "3B001" }

// refused は、サーバーがコミットを断ったと言える証拠があるかを返す。接続を切る FATAL は、断った証拠にしない。
func refused(err error) bool {
	pgErr, ok := errors.AsType[*pgconn.PgError](err)
	return ok && pgErr.SeverityUnlocalized == "ERROR" && pgErr.Code != "40003" && pgErr.Code != "08007"
}
