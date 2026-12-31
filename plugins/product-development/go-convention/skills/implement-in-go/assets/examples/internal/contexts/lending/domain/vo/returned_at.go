package vo

import "time"

const penaltyDays = 7

// ReturnedAt は、蔵書を返した時刻である。
type ReturnedAt struct{ v time.Time }

// NewReturnedAt は、保存先と同じマイクロ秒にそろえる。
func NewReturnedAt(t time.Time) ReturnedAt { return ReturnedAt{t.UTC().Truncate(time.Microsecond)} }
func (r ReturnedAt) Value() time.Time      { return r.v }

// Penalty は、期限の日を過ぎて返した時だけ、返した日の7日後までの罰則を返す。
func (r ReturnedAt) Penalty(due Due) (Penalty, bool) {
	if !libraryDay(r.v, 0).After(due.v) {
		return Penalty{}, false
	}
	return Penalty{libraryDay(r.v, penaltyDays)}, true
}
