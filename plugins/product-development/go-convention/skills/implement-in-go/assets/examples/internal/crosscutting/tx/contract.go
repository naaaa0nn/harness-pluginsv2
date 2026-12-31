package tx

import (
	"log/slog"

	"github.com/jackc/pgx/v5/pgxpool"

	"example.com/library/internal/crosscutting/errors"
)

// Manager は、書き込みのトランザクションを始める。参加できるのは PostgreSQL だけである。
type Manager struct {
	pool   *pgxpool.Pool
	logger *slog.Logger // 後始末の失敗を記録する
	simple bool         // pool の既定が単純プロトコルか。そうなら、始めずに ErrControl を返す
}

// ReadManager は、READ ONLY のトランザクションを始める。読み取り専用のロールの pool で組み立てる。
type ReadManager struct {
	pool   *pgxpool.Pool
	logger *slog.Logger
	simple bool
}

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
