package event

import (
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// ItemReturnedEvent は、蔵書が返されたことである。
type ItemReturnedEvent struct {
	item      sharedvo.ItemID
	loan      vo.LoanID // どの貸出が終わったか
	at        vo.ReturnedAt
	suspended *MemberSuspendedEvent // 遅れずに返せば nil
}

func NewItemReturnedEvent(item sharedvo.ItemID, loan vo.LoanID, at vo.ReturnedAt) ItemReturnedEvent {
	return ItemReturnedEvent{item: item, loan: loan, at: at, suspended: nil}
}

// NewLateItemReturnedEvent は、遅れて返されたことを、それが原因の貸出停止と一緒に表す。
func NewLateItemReturnedEvent(item sharedvo.ItemID, loan vo.LoanID, at vo.ReturnedAt, suspended MemberSuspendedEvent) ItemReturnedEvent {
	return ItemReturnedEvent{item: item, loan: loan, at: at, suspended: &suspended}
}

func (e ItemReturnedEvent) Item() sharedvo.ItemID     { return e.item }
func (e ItemReturnedEvent) Loan() vo.LoanID           { return e.loan }
func (e ItemReturnedEvent) ReturnedAt() vo.ReturnedAt { return e.at }

// MemberSuspended は、遅れた返却が原因の貸出停止を返す。
func (e ItemReturnedEvent) MemberSuspended() (MemberSuspendedEvent, bool) {
	if e.suspended == nil {
		return MemberSuspendedEvent{}, false
	}
	return *e.suspended, true
}
