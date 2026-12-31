// Package vo は、どのコンテキストでも意味と条件が同じ値オブジェクトである。値ごとにファイルを分ける。
package vo

import "uuid"

// MemberID は、図書館に登録した利用者の ID である。
type MemberID struct{ v uuid.UUID }

func NewMemberIDFromUUID(u uuid.UUID) MemberID { return MemberID{u} }
func (m MemberID) Value() uuid.UUID            { return m.v }
