package item

import (
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/domain/vo"
)

// available は、空きの蔵書である。
type available struct{ id itemvo.ItemID }

// RestoreAvailable は、保存した空きの蔵書を復元する。
func RestoreAvailable(id itemvo.ItemID) (Item, error) {
	if id.IsZero() {
		return nil, ErrMissingID
	}
	return available{id: id}, nil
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

func (available) sealed() {}
