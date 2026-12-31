package vo

import "time"

const loanDays = 14

// 図書館は、日付を日本時間で数える。
var libraryTime = time.FixedZone("JST", 9*60*60)

// LentAt は、蔵書を貸した時刻である。
type LentAt struct{ v time.Time }

func NewLentAt(t time.Time) LentAt { return LentAt{t.UTC()} }
func (l LentAt) Value() time.Time  { return l.v }
func (l LentAt) IsZero() bool      { return l.v.IsZero() }

// Due は、貸した日の14日後を返す。
func (l LentAt) Due() Due {
	y, m, d := l.v.In(libraryTime).Date()
	return Due{time.Date(y, m, d+loanDays, 0, 0, 0, 0, time.UTC)}
}
