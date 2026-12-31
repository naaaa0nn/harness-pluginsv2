package vo

import "time"

// Penalty は、遅れて返した人が借りられない期間の、最後の日である。
type Penalty struct{ lastDay time.Time }

func NewPenalty(lastDay time.Time) Penalty { return Penalty{dateOf(lastDay)} }
func (p Penalty) Value() time.Time         { return p.lastDay }

// Covers は、借りようとした日が、まだ罰則期間かを返す。最後の日も含む。
func (p Penalty) Covers(at LentAt) bool { return !libraryDay(at.v, 0).After(p.lastDay) }
