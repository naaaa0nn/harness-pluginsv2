package vo

import "time"

// SuspendedUntil は、貸出停止の最後の日である。
type SuspendedUntil struct{ v time.Time }

func NewSuspendedUntil(t time.Time) SuspendedUntil { return SuspendedUntil{dateOf(t)} }
func (s SuspendedUntil) Value() time.Time          { return s.v }

// Covers は、借りようとした日が、まだ貸出停止かを返す。最後の日も含む。
func (s SuspendedUntil) Covers(at LentAt) bool { return !libraryDay(at.v, 0).After(s.v) }
