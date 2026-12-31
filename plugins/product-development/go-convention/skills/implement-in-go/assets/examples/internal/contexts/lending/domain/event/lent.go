// Package event は、蔵書と借り手の両方の集約が使う、貸出で起きたことである。
// 生成関数は公開なので、集約の外でもイベントを作れる。本番で作るのは、集約のコマンドと marshaller だけにする。
package event

import (
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// Lent は、蔵書を貸したことである。
type Lent struct {
	item   sharedvo.ItemID
	number vo.LoanNumber
	member sharedvo.MemberID
	at     vo.LentAt
	due    vo.Due
}

// NewLent は、期限も受け取る。計算し直すと、日数の決まりを変えた時に、前に決めた期限まで変わる。
func NewLent(item sharedvo.ItemID, number vo.LoanNumber, member sharedvo.MemberID, at vo.LentAt, due vo.Due) Lent {
	return Lent{item: item, number: number, member: member, at: at, due: due}
}

func (e Lent) Item() sharedvo.ItemID     { return e.item }
func (e Lent) Number() vo.LoanNumber     { return e.number }
func (e Lent) Member() sharedvo.MemberID { return e.member }
func (e Lent) LentAt() vo.LentAt         { return e.at }
func (e Lent) Due() vo.Due               { return e.due }
