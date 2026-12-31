package item

import (
	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// onLoan は、貸出中の蔵書である。
type onLoan struct {
	id     sharedvo.ItemID
	loan   vo.LoanID
	member sharedvo.MemberID // 借りた人
	due    vo.Due
}

func NewOnLoan(id sharedvo.ItemID, loan vo.LoanID, member sharedvo.MemberID, due vo.Due) Item {
	return onLoan{id: id, loan: loan, member: member, due: due}
}

// 貸出中の蔵書は、貸せない。
func (i onLoan) Lend(borrowed event.ItemBorrowedEvent) (event.ItemLentEvent, error) {
	if borrowed.Item() != i.id { // 取り違えを、貸出中という業務の答えにしない
		return event.ItemLentEvent{}, ErrOtherItem
	}
	return event.ItemLentEvent{}, ErrItemOnLoan
}

// 貸出中の蔵書は、返せる。期限の日を過ぎていれば、借りた人を貸出停止にする。
func (i onLoan) Return(loan vo.LoanID, at vo.ReturnedAt) (event.ItemReturnedEvent, error) {
	if loan != i.loan { // 通すと、遅れて届いた要求が、次の人の貸出を終わらせる
		return event.ItemReturnedEvent{}, ErrItemChanged
	}
	if until, late := at.SuspendedUntil(i.due); late {
		return event.NewLateItemReturnedEvent(i.id, i.loan, at, event.NewMemberSuspendedEvent(i.member, at, until)), nil
	}
	return event.NewItemReturnedEvent(i.id, i.loan, at), nil
}

func (onLoan) sealed() {}
