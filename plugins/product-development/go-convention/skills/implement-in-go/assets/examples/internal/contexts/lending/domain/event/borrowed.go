package event

import (
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// Borrowed は、借り手が一冊借りたことである。蔵書を名指しするので、一つの答えを二冊に使い回せない。
// 蔵書が貸すまで成立しないので、保存も発行もしない。貸せば、同じことが、貸出の番号と返却期限もそろった Lent として残る。
type Borrowed struct {
	member sharedvo.MemberID
	item   sharedvo.ItemID
	at     vo.LentAt
}

func NewBorrowed(member sharedvo.MemberID, item sharedvo.ItemID, at vo.LentAt) Borrowed {
	return Borrowed{member: member, item: item, at: at}
}

func (e Borrowed) Member() sharedvo.MemberID { return e.member }
func (e Borrowed) Item() sharedvo.ItemID     { return e.item }
func (e Borrowed) LentAt() vo.LentAt         { return e.at }
