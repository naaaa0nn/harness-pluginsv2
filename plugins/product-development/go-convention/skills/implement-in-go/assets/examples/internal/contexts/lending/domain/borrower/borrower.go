// Package borrower は、借り手の集約と、そのリポジトリの interface である。
package borrower

import (
	"slices"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/crosscutting/errors"
	sharedvo "example.com/library/internal/shared/vo"
)

var (
	ErrOverdue   = errors.Define(errors.ErrPrecondition, "overdue", "返却期限を過ぎた蔵書を借りている")
	ErrSuspended = errors.Define(errors.ErrPrecondition, "member_suspended", "期限に遅れて返したので、貸出停止中")
	ErrLoanLimit = errors.Define(errors.ErrPrecondition, "loan_limit", "借りられる冊数の上限に達した")
)

const loanLimit = 10

// Borrower は、借り手である。借りている蔵書の期限と貸出停止を持ち、もう一冊借りられるかを答える。
type Borrower struct {
	id             sharedvo.MemberID
	dues           []vo.Due           // 貸出中の一件ごとに一つ
	suspendedUntil *vo.SuspendedUntil // 最も遅い貸出停止。一度も無ければ nil
}

func NewBorrower(id sharedvo.MemberID, dues []vo.Due, suspendedUntil *vo.SuspendedUntil) Borrower {
	return Borrower{id: id, dues: slices.Clone(dues), suspendedUntil: suspendedUntil}
}

// Borrow は、もう一冊借りる。延滞、貸出停止、上限の順に断る。
func (b Borrower) Borrow(item sharedvo.ItemID, at vo.LentAt) (event.ItemBorrowedEvent, error) {
	switch {
	case slices.ContainsFunc(b.dues, func(due vo.Due) bool { return due.OverdueAt(at) }):
		return event.ItemBorrowedEvent{}, ErrOverdue
	case b.suspendedUntil != nil && b.suspendedUntil.Covers(at):
		return event.ItemBorrowedEvent{}, ErrSuspended
	case len(b.dues) >= loanLimit:
		return event.ItemBorrowedEvent{}, ErrLoanLimit
	}
	return event.NewItemBorrowedEvent(item, b.id, at), nil
}
