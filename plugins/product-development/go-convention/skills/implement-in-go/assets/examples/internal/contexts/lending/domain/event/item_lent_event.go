// Package event は、蔵書と借り手の両方の集約が使う、貸出で起きたことである。
// 生成関数は公開なので、集約の外でもイベントを作れる。本番で作るのは、集約のコマンドだけにする。
package event

import (
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// ItemLentEvent は、蔵書を貸したことである。
type ItemLentEvent struct {
	item   sharedvo.ItemID
	member sharedvo.MemberID
	at     vo.LentAt
	due    vo.Due
}

func NewItemLentEvent(item sharedvo.ItemID, member sharedvo.MemberID, at vo.LentAt, due vo.Due) ItemLentEvent {
	return ItemLentEvent{item: item, member: member, at: at, due: due}
}

func (e ItemLentEvent) Item() sharedvo.ItemID     { return e.item }
func (e ItemLentEvent) Member() sharedvo.MemberID { return e.member }
func (e ItemLentEvent) LentAt() vo.LentAt         { return e.at }
func (e ItemLentEvent) Due() vo.Due               { return e.due }
