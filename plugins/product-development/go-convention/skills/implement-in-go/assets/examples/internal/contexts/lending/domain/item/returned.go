package item

import (
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
)

// Returned は、蔵書が返されたことである。
type Returned struct {
	item itemvo.ItemID
	loan itemvo.LoanID
}

func (e Returned) Item() itemvo.ItemID { return e.item }
func (e Returned) Loan() itemvo.LoanID { return e.loan }
