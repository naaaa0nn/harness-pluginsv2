// Package vo は、貸出の値オブジェクトである。
package vo

import (
	"time"
	"uuid"

	"example.com/library/internal/crosscutting/errors"
)

var ErrNegativeLentCount = errors.Define(errors.ErrInvalidInput, "lent_count_negative", "貸出冊数が負")

type LoanID struct{ v uuid.UUID }

func NewLoanIDFromUUID(u uuid.UUID) LoanID { return LoanID{u} }
func (i LoanID) Value() uuid.UUID          { return i.v }
func (i LoanID) String() string            { return i.v.String() }

type LentAt struct{ v time.Time }

func NewLentAt(t time.Time) LentAt { return LentAt{t.UTC()} }
func (l LentAt) Value() time.Time  { return l.v }

type Due struct{ v time.Time }

func NewDue(t time.Time) Due   { return Due{t} }
func (d Due) Value() time.Time { return d.v }
func (d Due) String() string   { return d.v.Format(time.DateOnly) }

type Version struct{ v int64 }

func NewVersion(n int64) Version { return Version{n} }
func (v Version) Value() int64   { return v.v }
func (v Version) Next() Version  { return Version{v.v + 1} }

type LentCount struct{ n int }

func NewLentCount(n int) (LentCount, error) {
	if n < 0 {
		return LentCount{}, ErrNegativeLentCount
	}
	return LentCount{n}, nil
}

func (c LentCount) Value() int { return c.n }

type Overdue struct{ v string }

var (
	NoOverdue  = Overdue{"none"}
	HasOverdue = Overdue{"overdue"}
)

// Standing は、利用者の貸出状況である。
type Standing struct {
	lent    LentCount
	overdue Overdue
}

func NewStanding(lent LentCount, overdue Overdue) Standing { return Standing{lent, overdue} }
func (s Standing) Lent() LentCount                         { return s.lent }
func (s Standing) Overdue() Overdue                        { return s.overdue }

// LibraryCalendar は、返却期限の日数を持つ。
type LibraryCalendar struct{ days int }

func NewLibraryCalendar(days int) LibraryCalendar { return LibraryCalendar{days} }

func (c LibraryCalendar) DueFor(at LentAt) Due {
	y, m, d := at.v.Date()
	return Due{time.Date(y, m, d+c.days, 0, 0, 0, 0, time.UTC)}
}
