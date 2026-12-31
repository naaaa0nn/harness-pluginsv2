package item

import (
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// Lent は、蔵書を貸したことである。
type Lent struct {
	item   sharedvo.ItemID
	loan   sharedvo.LoanID
	member sharedvo.MemberID
	at     itemvo.LentAt
}

func (e Lent) Item() sharedvo.ItemID     { return e.item }
func (e Lent) Loan() sharedvo.LoanID     { return e.loan }
func (e Lent) Member() sharedvo.MemberID { return e.member }
func (e Lent) LentAt() itemvo.LentAt     { return e.at }
func (e Lent) Due() itemvo.Due           { return e.at.Due() }
