# 横断の契約を Go の型と関数で書く

[横断の契約](contracts-overview.md)を Go の型と関数で示す。

## tx.Manager、tx.ReadManager と tx.Options

```go
package tx

// Manager は、書き込みのトランザクションを始める。参加できるのは PostgreSQL だけである。
type Manager struct {
	pool   *pgxpool.Pool
	logger *slog.Logger // 後始末の失敗を記録する
	simple bool         // pool の既定が単純プロトコルか。そうなら、始めずに ErrControl を返す
}

func NewPostgresManager(pool *pgxpool.Pool, logger *slog.Logger) *Manager

// Run は、fn を一つのトランザクションの中で実行し、コミットした試行の値を返す。error の時は、必ず T のゼロ値を返す。
// fn が error を返したら、書き込みをロールバックして、その error を返す。ただし Serializable では、先にコミットで読んだものを確かめ、コミットが失敗したら、fn の error でなくコミットの失敗を返す。SQL の失敗を飲み込んで nil を返したら、ErrRolledBack を返す。
// DB が 40001 か 40P01 を返したら、fn が付け替えても飲み込んでも、fn の初めからリトライする。回数と待ち時間はマネージャーが持ち、上限に達したら「同時更新で競合した」を返す。
// COMMIT を送った後に、不成立の証拠が無ければ、成否不明の印（errors.ErrOutcomeUnknown）を付けて返し、リトライしない。
func (m *Manager) Run[T any](ctx context.Context, opts Options, fn func(ctx context.Context) (T, error)) (T, error)

// ReadManager は、READ ONLY のトランザクションを始める。読み取り専用のロールの pool で組み立てる。
type ReadManager struct {
	pool   *pgxpool.Pool
	logger *slog.Logger
	simple bool
}

func NewPostgresReadManager(pool *pgxpool.Pool, logger *slog.Logger) *ReadManager

// Read は、fn を READ ONLY のトランザクションの中で実行する。指定とリトライは Run と同じで、成否不明の印は付けない。
func (m *ReadManager) Read[T any](ctx context.Context, opts Options, fn func(ctx context.Context) (T, error)) (T, error)

// Options は、呼ぶ側が決まりから選ぶ指定である。
type Options struct {
	Isolation Isolation // ReadCommitted か RepeatableRead（封じた型）。ゼロ値は無効
}

// どれも書いた人の誤りである。何もコミットしていないので、成否不明の印は付けない。
var (
	ErrNoIsolation = errors.Define(errors.ErrInternal, "tx_no_isolation", "分離レベルが無い")
	ErrNested      = errors.Define(errors.ErrInternal, "tx_nested", "トランザクションを入れ子にできない")
	ErrRolledBack  = errors.Define(errors.ErrInternal, "tx_rolled_back", "SQL の失敗を飲み込んだので、トランザクションを取り消した")
	ErrControl     = errors.Define(errors.ErrInternal, "tx_control", "処理の中から、トランザクションを制御できる形で SQL を送ろうとした")
	ErrResultOpen  = errors.Define(errors.ErrInternal, "tx_result_open", "読んだ結果を閉じずに、処理が終わった")
	ErrFinished    = errors.Define(errors.ErrInternal, "tx_finished", "終わったトランザクションを使った")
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

トランザクションを ctx に登録する関数は `internal/crosscutting/internal/txcontext` に置き、`Exec`、`Query`、`QueryRow` と、トランザクション開始時の分離レベルを返すメソッドを持つ型だけを受け取る。Go の `internal` の規則により、この登録関数を呼べるのは `internal/crosscutting` 以下のパッケージだけである。`*pgxpool.Pool` には分離レベルを返すメソッドがないので、トランザクションとして登録できない。`tx.Manager` と `tx.ReadManager` は、接続を非公開フィールドに持つ型の値を登録関数に渡す。`Rows` も、`Conn()` が `nil` を返す型で包む。`pgx.Tx` のまま渡すと、型アサーションで `Commit` と接続を取り出せる。

## rdb.Translate

```go
// Constraints は、制約（一意、外部キー、CHECK）の名前から具体エラーへの対応である。例: "active_loan_item_id_key" → item.ErrItemOnLoan。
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
