// Package vo は、貸出のコンテキストの中で、二つ以上の集約が使う値オブジェクトである。ほかのコンテキストからは使わない。
package vo

import "uuid"

// MemberID は、図書館に登録した利用者の ID である。
type MemberID struct{ v uuid.UUID }

func NewMemberIDFromUUID(u uuid.UUID) MemberID { return MemberID{u} }
func (m MemberID) Value() uuid.UUID            { return m.v }
func (m MemberID) String() string              { return m.v.String() }
