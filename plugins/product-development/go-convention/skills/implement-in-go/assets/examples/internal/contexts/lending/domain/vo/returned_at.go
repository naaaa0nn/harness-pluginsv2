package vo

import "time"

const suspensionDays = 7

// ReturnedAt は、蔵書を返した時刻である。
type ReturnedAt struct{ v time.Time }

// NewReturnedAt は、保存先と同じマイクロ秒にそろえる。
func NewReturnedAt(t time.Time) ReturnedAt { return ReturnedAt{t.UTC().Truncate(time.Microsecond)} }
func (r ReturnedAt) Value() time.Time      { return r.v }

// SuspendedUntil は、期限の日を過ぎて返した時だけ、貸出停止の最後の日を返す。返した日の7日後である。
func (r ReturnedAt) SuspendedUntil(due Due) (SuspendedUntil, bool) {
	if !libraryDay(r.v, 0).After(due.v) {
		return SuspendedUntil{}, false
	}
	return SuspendedUntil{libraryDay(r.v, suspensionDays)}, true
}
