package item

import (
	sharedvo "example.com/library/internal/shared/vo"
)

// Returned は、蔵書が返されたことである。
type Returned struct {
	item sharedvo.ItemID
	loan sharedvo.LoanID
}

func (e Returned) Item() sharedvo.ItemID { return e.item }
func (e Returned) Loan() sharedvo.LoanID { return e.loan }
