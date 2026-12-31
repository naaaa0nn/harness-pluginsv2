package vo

import "time"

const loanDays = 14

// LentAt は、蔵書を貸した時刻である。
type LentAt struct{ v time.Time }

// NewLentAt は、保存先と同じマイクロ秒にそろえる。
func NewLentAt(t time.Time) LentAt { return LentAt{t.UTC().Truncate(time.Microsecond)} }
func (l LentAt) Value() time.Time  { return l.v }

// Due は、貸した日の14日後を返す。
func (l LentAt) Due() Due { return Due{libraryDay(l.v, loanDays)} }
