package vo

import "time"

// Due は、返却期限の日付である。
type Due struct{ v time.Time }

func NewDue(t time.Time) Due   { return Due{t} }
func (d Due) Value() time.Time { return d.v }
func (d Due) String() string   { return d.v.Format(time.DateOnly) }
