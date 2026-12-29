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
// fn の error の連鎖かコミットの答えに 40001 か 40P01 があれば、fn の初めからやり直す。回数と待つ幅はマネージャーが持ち、使い切れば「同時更新で競合した」を返す。
// COMMIT を送った後に、不成立の証拠が無ければ、成否不明の印（errors.ErrOutcomeUnknown）を付けて返し、やり直さない。
func (m *Manager) Run[T any](ctx context.Context, opts Options, fn func(ctx context.Context) (T, error)) (T, error)

// ReadManager は、READ ONLY・REPEATABLE READ のトランザクションを始める。読み取り専用のロールの pool で組み立てる。
type ReadManager struct {
	pool   *pgxpool.Pool
	logger *slog.Logger
}

func NewPostgresReadManager(pool *pgxpool.Pool, logger *slog.Logger) *ReadManager

// Read は、COMMIT を送らず ROLLBACK で終える。やり直しは Run と同じにする。
func (m *ReadManager) Read[T any](ctx context.Context, fn func(ctx context.Context) (T, error)) (T, error)

// Options は、呼ぶ側が決まりから選ぶ指定である。
type Options struct {
	Isolation Isolation // ReadCommitted、RepeatableRead、Serializable（封じた型）。ゼロ値は無効
}

// どれも書いた人の誤りである。成否を確かめられない ErrEnded だけは、成否不明の印を付ける。
var (
	ErrNoIsolation = errors.Define(errors.ErrInternal, "tx_no_isolation", "分離レベルが無い")
	ErrNested      = errors.Define(errors.ErrInternal, "tx_nested", "トランザクションを入れ子にできない")
	ErrRolledBack  = errors.Define(errors.ErrInternal, "tx_rolled_back", "SQL の失敗を飲み込んだので、トランザクションが取り消された")
	ErrEnded       = errors.OutcomeUnknown(errors.Define(errors.ErrInternal, "tx_ended", "処理が自分でトランザクションを終わらせた"))
)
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

// ErrNoTransaction は、トランザクションの無い ctx から Executor を求めた呼び方の間違いである。
var ErrNoTransaction = errors.Define(errors.ErrInternal, "tx_missing", "コンテキストにトランザクションが無い")

func ExecutorFromContext(ctx context.Context) (Executor, error)
```

ctx に入れる関数は `internal/crosscutting/internal/txcontext` に置き、`pgx.Tx` だけを受け取る。Go の `internal` の決まりで、横断的関心事の外からは呼べない。`*pgxpool.Pool` は `pgx.Tx` を満たさないので、トランザクションとして登録できない。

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
