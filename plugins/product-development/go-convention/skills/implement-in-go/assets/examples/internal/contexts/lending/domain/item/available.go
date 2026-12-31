package item

import (
	"time"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// available は、空きの蔵書である。
type available struct {
	id   sharedvo.ItemID
	next vo.LoanNumber // 次の貸出の番号
	last time.Time     // 最後に何かが起きた時刻。一度も貸していなければゼロ値
}

// 空きの蔵書は、この蔵書を借りた借り手に貸せる。
func (i available) Lend(borrowed event.Borrowed) (event.Lent, error) {
	at := borrowed.LentAt()
	switch {
	case borrowed == (event.Borrowed{}):
		return event.Lent{}, ErrMissingBorrowed
	case borrowed.Item() != i.id:
		return event.Lent{}, ErrOtherItem
	case at.Value().IsZero():
		return event.Lent{}, ErrMissingTime
	case at.Value().Before(i.last): // 要求を受けた後に、別の貸出か返却が成立している
		return event.Lent{}, ErrItemChanged
	}
	return event.NewLent(i.id, i.next, borrowed.Member(), at, at.Due()), nil
}

// 空きの蔵書は、返せない。
func (available) Return(vo.ReturnedAt) (event.Returned, error) {
	return event.Returned{}, ErrItemNotOnLoan
}

func (available) sealed() {}
