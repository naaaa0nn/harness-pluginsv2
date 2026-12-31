# Go でトランザクションを開始し、参加する

**指定を忘れたら、動くのでなく止まる。分からないことは、分からないと返す。** 忘れても動く既定値や代わりの経路があると、誤りはテストを通り、同時実行や障害の時に初めて現れる。

まず導入先に同等の部品があるか調べ、必要な保証を満たせば使う（[推奨の適用基準](../../../../internal/using-recommendations/SKILL.md)）。例は PostgreSQL と pgx/v5 である。契約と本番の実装は `internal/crosscutting/<目的>` に置き、業務の package を import しない。

## 1. トランザクションの始まりと終わりは、一つの部品だけが書く

**usecase は一緒にコミットする処理を関数で `tx.Manager` に渡す。`BEGIN` と `COMMIT` はマネージャーだけが書く。** マネージャーは途中の `return`、中断、panic でも接続を返し、コミットの応答がなく不成立の証拠もなければ、成否不明として返す。usecase ごとに終え方を書くと、漏れが本番で接続枯渇や処理の二重成立を招く。usecase が渡す関数は競合時に再実行されうる。

**`Run` で包めば ACID がすべて手に入る、と考えない。** マネージャーの責務は、DB の保証を保ち、結果をそのまま伝えることに限る。業務の可否判定、整合性を保証する仕組みの選択、外部への送信、成否不明時の照合は、マネージャーの責務から外す。[`Run` と `Read` を呼ぶのは usecase だけ](../usecase/usecase.md#2-一緒に成り立つ変更は一度に取り消せないことはその外で行う)である。マネージャーを作るか直す時は、[トランザクションマネージャー](transaction-manager.md)で ACID の責務分担と防ぐ障害を確認する。使うだけなら、この資料で足りる。

## 2. 忘れたら、動くのでなく止まる

**分離レベルの指定やトランザクションへの参加が欠けたら、エラーにする。** 既定の分離レベルや pool に切り替えると、整合性を守る方式を選び忘れてもコードから見分けられない。代わりの経路で続けてよいのは、切り替えが合意済みで、失敗が記録に残り、切り替え先でも同じ結果を保証できる時だけである。単純な更新でも分離レベルを明示し、読み取り専用のロールを管理する。

- **実装者は `Run` と `Read` の両方で、分離レベルを `tx.Options` に毎回指定する。** 指定がなければマネージャーは開始せず、「内部エラー」を返す。分離レベルは名前を付けた `tx.Options` の変数に指定し、守る業務ルールと、その分離レベルを選んだ理由をコメントに書く。仕組みは[選ぶ順](../../../../internal/concurrency-control/SKILL.md)に従う。`fn` の中の SQL では[変えられない](transaction-manager.md#2-選んだ保証を書き忘れでも途中でも弱めない)。原則は `ReadCommitted` である。選ぶ順の最後まで当てはまらない決まりだけは、[直列化可能な分離レベルの規約](serializable.md)に従う。
- **DB アクセスにはトランザクションへの参加を必須にし、参加させるのはマネージャーに限る。** マネージャーはトランザクションを ctx で渡す。DB を使う側は `rdb.ExecutorFromContext` で取り出し、無ければエラーを返す。pool に切り替えると、usecase がロールバックしても更新が残る。リポジトリとクエリサービスの引数に pgx の型が出ないので、usecase は永続化の製品を知らずに済む。ctx への設定関数は、[ほかの package から呼べないようにする](transaction-manager.md#4-トランザクションの外で書かせない)。シグネチャでは参加の要否を示せないため、ctx にトランザクションがない場合をテストする。
- **読み取りは `tx.ReadManager` の `Read` で始め、書き込めない専用の DB ロールの pool を使う。** `Read` は `READ ONLY` で始める。読み取りの分離レベルは、[usecase が選ぶ](../usecase/usecase.md#2-一緒に成り立つ変更は一度に取り消せないことはその外で行う)。`Manager` とは別の型なので、取り違えるとコンパイルが通らない。`READ ONLY` は `fn` から外せないが、始める前の設定や組み立ての誤りに備え、ロールでも防ぐ。読み取り対象に限って専用の DB ロールに権限を与え、ロールの継承、`PUBLIC` の権限、書き込みを行う関数を経由して書き込める経路もふさぐ。`Run` の中で呼ばれたら、参加せずに拒む。

## コミットの成否とリトライを区別する

**`COMMIT` を送った後は、不成立の証拠が無ければ、マネージャーは成否不明の印（`errors.ErrOutcomeUnknown`）を付けて返し、リトライしない。** 先のコミットで業務の変更が成立していれば、マネージャーがリトライすると同じ変更が二重に成立しうる。[成否不明の後の照合・再送・引き継ぎ](../failures/resume-failed-operations.md#照合再送引き継ぎを決める)は操作ごとの処理契約で決める。

**DB が同時更新の競合で試行をアボートした場合（40001、40P01）、`tx.Manager` だけが `fn` を読み取りからリトライする。** usecase に同じループを重ねず、するかどうかも選ばせない。`fn` に入れてよいのは、ロールバックして初めから実行しても、副作用が残らない処理だけである。[副作用を残さない実装](transaction-manager.md#5-ロールバックした試行の副作用を残さない)に従う。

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

`Serializable` は、通常の二つの分離レベルで守れない決まりに限って追加する。[直列化可能な分離レベルの規約](serializable.md)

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

変更が影響する境界で、コミットとロールバックを確かめる。
