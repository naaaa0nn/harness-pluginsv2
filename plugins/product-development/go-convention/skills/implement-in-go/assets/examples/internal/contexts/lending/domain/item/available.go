package item

import (
	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// available は、空きの蔵書である。
type available struct{ id sharedvo.ItemID }

func NewAvailable(id sharedvo.ItemID) Item { return available{id: id} }

// 空きの蔵書は、この蔵書を借りた借り手に貸せる。
func (i available) Lend(borrowed event.ItemBorrowedEvent) (event.ItemLentEvent, error) {
	if borrowed.Item() != i.id {
		return event.ItemLentEvent{}, ErrOtherItem
	}
	at := borrowed.LentAt()
	return event.NewItemLentEvent(i.id, borrowed.Member(), at, at.Due()), nil
}

// 空きの蔵書は、返せない。
func (available) Return(vo.LoanID, vo.ReturnedAt) (event.ItemReturnedEvent, error) {
	return event.ItemReturnedEvent{}, ErrItemNotOnLoan
}

func (available) sealed() {}
