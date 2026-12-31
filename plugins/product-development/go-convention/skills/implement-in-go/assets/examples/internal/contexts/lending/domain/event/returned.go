package event

import (
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// Returned は、蔵書が返されたことである。
type Returned struct {
	item    sharedvo.ItemID
	number  vo.LoanNumber // 何回目の貸出を返したか
	at      vo.ReturnedAt
	penalty *vo.Penalty // 遅れずに返せば nil
}

func NewReturned(item sharedvo.ItemID, number vo.LoanNumber, at vo.ReturnedAt) Returned {
	return Returned{item: item, number: number, at: at, penalty: nil}
}

// NewLateReturned は、期限の日を過ぎて返したことを、その時に決まった罰則と一緒に表す。
func NewLateReturned(item sharedvo.ItemID, number vo.LoanNumber, at vo.ReturnedAt, penalty vo.Penalty) Returned {
	return Returned{item: item, number: number, at: at, penalty: &penalty}
}

func (e Returned) Item() sharedvo.ItemID     { return e.item }
func (e Returned) Number() vo.LoanNumber     { return e.number }
func (e Returned) ReturnedAt() vo.ReturnedAt { return e.at }

// Penalty は、遅れて返した時に決まった罰則を返す。
func (e Returned) Penalty() (vo.Penalty, bool) {
	if e.penalty == nil {
		return vo.Penalty{}, false
	}
	return *e.penalty, true
}
