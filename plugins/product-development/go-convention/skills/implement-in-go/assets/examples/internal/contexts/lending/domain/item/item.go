package item

import (
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// Item は、蔵書である。空きか貸出中のどちらかである。
//
//sumtype:decl
type Item interface {
	Lend(id sharedvo.LoanID, permit vo.BorrowPermit, at itemvo.LentAt) (LendResult, error)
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
