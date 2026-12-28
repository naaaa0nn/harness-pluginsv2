# 横断的関心事の型の契約

本文の契約を Go の型と関数で示す。

## tx.Manager、tx.ReadManager と tx.Options

```go
package tx

// Manager は、書き込みのトランザクションを始める。参加できるのは PostgreSQL だけである。
type Manager struct {
	pool   *pgxpool.Pool
	logger *slog.Logger // 後始末の失敗を記録する
}

func NewPostgresManager(pool *pgxpool.Pool, logger *slog.Logger) *Manager

// Run は、fn を一つのトランザクションの中で実行し、コミットした試行の値を返す。error の時は、必ず T のゼロ値を返す。
// コミットを要求した後に結果を確かめられなければ、Translate を通さず errors.ErrOutcomeUnknown を返し、やり直さない。
func (m *Manager) Run[T any](ctx context.Context, opts Options, fn func(ctx context.Context) (T, error)) (T, error)

// ReadManager は、READ ONLY のトランザクションを始める。読み取り専用のロールの pool で組み立てる。
type ReadManager struct {
	pool   *pgxpool.Pool
	logger *slog.Logger
}

func NewPostgresReadManager(pool *pgxpool.Pool, logger *slog.Logger) *ReadManager

// Read は、値の返し方を Run と同じにする。
func (m *ReadManager) Read[T any](ctx context.Context, opts Options, fn func(ctx context.Context) (T, error)) (T, error)

// Options は、業務制約を守る分離レベルとやり直しである。どの項目も省略しない。
type Options struct {
	Isolation  Isolation // ReadCommitted、RepeatableRead、Serializable（封じた型）
	RetryOn    Retry     // やり直す失敗。SerializationFailure など（封じた型）。やり直さないなら NoRetry
	MaxRetries int       // RetryOn に当たったとき、fn を最初から呼び直す上限の回数
}
```

型引数を持つメソッドを使えない Go では、`tx.Run(ctx, m, opts, fn)` の形の package 関数にする。返す値が無い操作は、`struct{}` を返す。

## rdb.Executor

```go
package rdb

// Executor は、トランザクションの中で読み書きする。sqlc の DBTX を満たす。
type Executor interface {
	Exec(ctx context.Context, sql string, args ...any) (pgconn.CommandTag, error)
	Query(ctx context.Context, sql string, args ...any) (pgx.Rows, error)
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
}

// ErrNoTransaction は、トランザクションの無い ctx から Executor を求めた呼び方の間違いで、分類不能を土台にする。
var ErrNoTransaction = errors.Define(errors.ErrUnclassified, "コンテキストにトランザクションが無い")

func WithExecutor(ctx context.Context, e Executor) context.Context
func ExecutorFromContext(ctx context.Context) (Executor, error)
```

## rdb.Translate

```go
// Constraints は、制約（一意、外部キー、CHECK）の名前から具体エラーへの対応である。例: "active_loan_book_id_key" → domain.ErrBookOnLoan。
type Constraints map[string]*errors.Error

func Translate(ctx context.Context, err error, constraints Constraints) error

var sqlStatePattern = regexp.MustCompile(`^[0-9A-Z]{5}$`)

func SQLState(err error) string {
	if pgErr, ok := errors.AsType[*pgconn.PgError](err); ok && pgErr != nil && sqlStatePattern.MatchString(pgErr.Code) {
		return pgErr.SQLState()
	}
	return ""
}
```

## clock.Clock と idgen.Generator

```go
package clock

// Clock は、現在時刻を返す。本番の System は UTC で返す。
type Clock interface {
	Now() time.Time
}

package idgen

// Generator は、業務上の意味を持たない UUID を返す。
type Generator interface {
	NewID() uuid.UUID
}
```
