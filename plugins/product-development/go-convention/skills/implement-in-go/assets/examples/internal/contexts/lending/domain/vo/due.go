package vo

import "time"

// Due は、返却期限の日付である。
type Due struct{ v time.Time }

func NewDue(t time.Time) Due   { return Due{dateOf(t)} }
func (d Due) Value() time.Time { return d.v }

// OverdueAt は、借りようとした時に、期限の日を過ぎているかを返す。当日は過ぎていない。
func (d Due) OverdueAt(at LentAt) bool { return libraryDay(at.v, 0).After(d.v) }
