package item

import (
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/domain/vo"
)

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
