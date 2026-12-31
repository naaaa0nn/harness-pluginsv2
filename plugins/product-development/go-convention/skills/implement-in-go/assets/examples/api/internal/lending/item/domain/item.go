package domain

import (
	itemvo "example.com/library/api/internal/lending/item/domain/vo"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/shared/vo"
)

var (
	ErrItemOnLoan    = errors.Define(errors.ErrPrecondition, "item_on_loan", "蔵書は貸出中")
	ErrItemNotOnLoan = errors.Define(errors.ErrPrecondition, "item_not_on_loan", "蔵書は貸出中でない")
	ErrMissingID     = errors.Define(errors.ErrInternal, "id_missing", "蔵書か貸出の ID が無い")
	ErrMissingPermit = errors.Define(errors.ErrInternal, "permit_missing", "貸出の許可が無い")
	ErrMissingLentAt = errors.Define(errors.ErrInternal, "lent_at_missing", "貸した時刻が無い")
)

// Item は、蔵書である。空きか貸出中のどちらかである。
//
//sumtype:decl
type Item interface {
	Lend(id itemvo.LoanID, permit vo.BorrowPermit, at itemvo.LentAt) (LendResult, error)
	Return() (ReturnResult, error)
	sealed()
}

type LendResult struct {
	Next  Item
	Event Lent
}

type ReturnResult struct {
	Next  Item
	Event Returned
}

type available struct{ id itemvo.ItemID }

type onLoan struct {
	id   itemvo.ItemID
	loan itemvo.LoanID
}

// 空きの蔵書は、許可のある利用者に貸せる。
func (i available) Lend(id itemvo.LoanID, permit vo.BorrowPermit, at itemvo.LentAt) (LendResult, error) {
	if id.IsZero() {
		return LendResult{}, ErrMissingID
	}
	if permit.IsZero() {
		return LendResult{}, ErrMissingPermit
	}
	if at.IsZero() {
		return LendResult{}, ErrMissingLentAt
	}
	return LendResult{
		Next:  onLoan{id: i.id, loan: id},
		Event: Lent{item: i.id, loan: id, member: permit.Member(), at: at},
	}, nil
}

// 空きの蔵書は、返せない。
func (available) Return() (ReturnResult, error) {
	return ReturnResult{}, ErrItemNotOnLoan
}

// 貸出中の蔵書は、貸せない。
func (onLoan) Lend(itemvo.LoanID, vo.BorrowPermit, itemvo.LentAt) (LendResult, error) {
	return LendResult{}, ErrItemOnLoan
}

// 貸出中の蔵書は、返すと空きになる。
func (i onLoan) Return() (ReturnResult, error) {
	return ReturnResult{Next: available{id: i.id}, Event: Returned{item: i.id, loan: i.loan}}, nil
}

func (available) sealed() {}
func (onLoan) sealed()    {}

// RestoreAvailable は、保存した空きの蔵書を復元する。
func RestoreAvailable(id itemvo.ItemID) (Item, error) {
	if id.IsZero() {
		return nil, ErrMissingID
	}
	return available{id: id}, nil
}

// RestoreOnLoan は、保存した貸出中の蔵書を復元する。
func RestoreOnLoan(id itemvo.ItemID, loan itemvo.LoanID) (Item, error) {
	if id.IsZero() || loan.IsZero() {
		return nil, ErrMissingID
	}
	return onLoan{id: id, loan: loan}, nil
}

// Lent は、蔵書を貸したことである。
type Lent struct {
	item   itemvo.ItemID
	loan   itemvo.LoanID
	member vo.MemberID
	at     itemvo.LentAt
}

func (e Lent) Item() itemvo.ItemID   { return e.item }
func (e Lent) Loan() itemvo.LoanID   { return e.loan }
func (e Lent) Member() vo.MemberID   { return e.member }
func (e Lent) LentAt() itemvo.LentAt { return e.at }
func (e Lent) Due() itemvo.Due       { return e.at.Due() }

// Returned は、蔵書が返されたことである。
type Returned struct {
	item itemvo.ItemID
	loan itemvo.LoanID
}

func (e Returned) Item() itemvo.ItemID { return e.item }
func (e Returned) Loan() itemvo.LoanID { return e.loan }
