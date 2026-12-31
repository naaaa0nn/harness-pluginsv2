package event

import (
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// ItemBorrowedEvent は、借り手が蔵書を借りたことである。蔵書を名指しするので、一つの答えを二冊に使い回せない。
// 蔵書が貸すまで成立しないので、保存も発行もしない。貸せば、同じことが、返却期限もそろった ItemLentEvent として残る。
type ItemBorrowedEvent struct {
	item   sharedvo.ItemID
	member sharedvo.MemberID
	at     vo.LentAt
}

func NewItemBorrowedEvent(item sharedvo.ItemID, member sharedvo.MemberID, at vo.LentAt) ItemBorrowedEvent {
	return ItemBorrowedEvent{item: item, member: member, at: at}
}

func (e ItemBorrowedEvent) Item() sharedvo.ItemID     { return e.item }
func (e ItemBorrowedEvent) Member() sharedvo.MemberID { return e.member }
func (e ItemBorrowedEvent) LentAt() vo.LentAt         { return e.at }
