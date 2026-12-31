package item

import (
	"time"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// onLoan は、貸出中の蔵書である。
type onLoan struct {
	id     sharedvo.ItemID
	number vo.LoanNumber
	due    vo.Due
	last   time.Time // 最後に何かが起きた時刻
}

// 貸出中の蔵書は、貸せない。
func (i onLoan) Lend(borrowed event.Borrowed) (event.Lent, error) {
	if borrowed.Item() != i.id { // 取り違えを、貸出中という業務の答えにしない
		return event.Lent{}, ErrOtherItem
	}
	return event.Lent{}, ErrItemOnLoan
}

// 貸出中の蔵書は、返せる。期限の日を過ぎていれば、借りた人の罰則が決まる。
func (i onLoan) Return(at vo.ReturnedAt) (event.Returned, error) {
	if at.Value().IsZero() {
		return event.Returned{}, ErrMissingTime
	}
	if !at.Value().After(i.last) { // 通すと、操作の後に始まった次の人の貸出を終わらせる。同じ時刻は、丸めで先後が消えている
		return event.Returned{}, ErrItemChanged
	}
	if penalty, late := at.Penalty(i.due); late {
		return event.NewLateReturned(i.id, i.number, at, penalty), nil
	}
	return event.NewReturned(i.id, i.number, at), nil
}

func (onLoan) sealed() {}
