package item

import (
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// onLoan は、貸出中の蔵書である。
type onLoan struct {
	id   sharedvo.ItemID
	loan sharedvo.LoanID
}

// RestoreOnLoan は、保存した貸出中の蔵書を復元する。
func RestoreOnLoan(id sharedvo.ItemID, loan sharedvo.LoanID) (Item, error) {
	if id == (sharedvo.ItemID{}) || loan == (sharedvo.LoanID{}) {
		return nil, ErrMissingID
	}
	return onLoan{id: id, loan: loan}, nil
}

// 貸出中の蔵書は、貸せない。
func (onLoan) Lend(sharedvo.LoanID, vo.BorrowPermit, itemvo.LentAt) (LendResult, error) {
	return LendResult{}, ErrItemOnLoan
}

// 貸出中の蔵書は、返すと空きになる。
func (i onLoan) Return() (ReturnResult, error) {
	return ReturnResult{Next: available{id: i.id}, Event: Returned{item: i.id, loan: i.loan}}, nil
}

func (onLoan) sealed() {}
