package item

import (
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/domain/vo"
)

// onLoan は、貸出中の蔵書である。
type onLoan struct {
	id   itemvo.ItemID
	loan itemvo.LoanID
}

// RestoreOnLoan は、保存した貸出中の蔵書を復元する。
func RestoreOnLoan(id itemvo.ItemID, loan itemvo.LoanID) (Item, error) {
	if id.IsZero() || loan.IsZero() {
		return nil, ErrMissingID
	}
	return onLoan{id: id, loan: loan}, nil
}

// 貸出中の蔵書は、貸せない。
func (onLoan) Lend(itemvo.LoanID, vo.BorrowPermit, itemvo.LentAt) (LendResult, error) {
	return LendResult{}, ErrItemOnLoan
}

// 貸出中の蔵書は、返すと空きになる。
func (i onLoan) Return() (ReturnResult, error) {
	return ReturnResult{Next: available{id: i.id}, Event: Returned{item: i.id, loan: i.loan}}, nil
}

func (onLoan) sealed() {}
