// Package borrower は、借り手の集約と、そのリポジトリの interface である。
package borrower

import (
	"slices"
	"time"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/crosscutting/errors"
	sharedvo "example.com/library/internal/shared/vo"
)

var (
	ErrOverdue       = errors.Define(errors.ErrPrecondition, "overdue", "返却期限を過ぎた蔵書を借りている")
	ErrPenaltyPeriod = errors.Define(errors.ErrPrecondition, "penalty_period", "期限に遅れて返したので、まだ借りられない")
	ErrLoanLimit     = errors.Define(errors.ErrPrecondition, "loan_limit", "借りられる冊数の上限に達した")
	// ErrBorrowerChanged は、借りる操作を始めた後に、借り手の別の蔵書が返されたことを表す。
	ErrBorrowerChanged = errors.Define(errors.ErrConflict, "borrower_changed", "借り手の状態が先に変わった")
	ErrMissingInput    = errors.Define(errors.ErrInternal, "borrow_input_missing", "借りる蔵書か、借りる時刻が無い")
)

const loanLimit = 10

// Borrower は、借り手である。いま借りている蔵書と罰則期間を持ち、もう一冊借りられるかを答える。
type Borrower struct {
	id         sharedvo.MemberID
	dues       []vo.Due
	penalties  []vo.Penalty
	lastReturn time.Time // 最後に返した時刻。一度も返していなければゼロ値
}

// loan は、一回の貸出を指す。蔵書と、その蔵書の何回目かで一つに定まる。
type loan struct {
	item   sharedvo.ItemID
	number vo.LoanNumber
}

// Restore は、借り手に起きた出来事から、いまの借り手を組み立てる。
func Restore(id sharedvo.MemberID, history event.History) Borrower {
	returned := map[loan]bool{}
	var penalties []vo.Penalty
	var lastReturn time.Time
	for _, evt := range history.Returns() {
		returned[loan{evt.Item(), evt.Number()}] = true
		if penalty, late := evt.Penalty(); late {
			penalties = append(penalties, penalty)
		}
		if at := evt.ReturnedAt().Value(); at.After(lastReturn) {
			lastReturn = at
		}
	}
	var dues []vo.Due // 返していない貸出の期限
	for _, lent := range history.Lents() {
		if !returned[loan{lent.Item(), lent.Number()}] {
			dues = append(dues, lent.Due())
		}
	}
	return Borrower{id: id, dues: dues, penalties: penalties, lastReturn: lastReturn}
}

// Borrow は、もう一冊借りる。先に変わった、延滞、罰則期間、上限の順に断る。
func (b Borrower) Borrow(item sharedvo.ItemID, at vo.LentAt) (event.Borrowed, error) {
	switch {
	case item == (sharedvo.ItemID{}) || at.Value().IsZero():
		return event.Borrowed{}, ErrMissingInput
	case at.Value().Before(b.lastReturn): // 通すと、後で空いた枠を使い、その時刻に11冊借りたことになる
		return event.Borrowed{}, ErrBorrowerChanged
	case slices.ContainsFunc(b.dues, func(due vo.Due) bool { return due.OverdueAt(at) }):
		return event.Borrowed{}, ErrOverdue
	case slices.ContainsFunc(b.penalties, func(penalty vo.Penalty) bool { return penalty.Covers(at) }):
		return event.Borrowed{}, ErrPenaltyPeriod
	case len(b.dues) >= loanLimit:
		return event.Borrowed{}, ErrLoanLimit
	}
	return event.NewBorrowed(b.id, item, at), nil
}
