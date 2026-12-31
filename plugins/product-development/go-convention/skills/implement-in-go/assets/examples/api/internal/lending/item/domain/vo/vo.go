// Package vo は、蔵書の値オブジェクトである。
package vo

import (
	"time"
	"uuid"

	"example.com/library/internal/crosscutting/errors"
)

var ErrMalformedItemID = errors.Define(errors.ErrInvalidInput, "item_id_malformed", "蔵書の ID の形式が不正")

type ItemID struct{ v uuid.UUID }

func NewItemIDFromUUID(u uuid.UUID) ItemID { return ItemID{u} }
func (i ItemID) Value() uuid.UUID          { return i.v }
func (i ItemID) String() string            { return i.v.String() }
func (i ItemID) IsZero() bool              { return i.v == uuid.UUID{} }

func ParseItemID(s string) (ItemID, error) {
	u, err := uuid.Parse(s)
	if err != nil {
		return ItemID{}, ErrMalformedItemID
	}
	return ItemID{u}, nil
}

// LoanID は、一回の貸出の ID である。同じ蔵書でも、貸すたびに変わる。
type LoanID struct{ v uuid.UUID }

func NewLoanIDFromUUID(u uuid.UUID) LoanID { return LoanID{u} }
func (i LoanID) Value() uuid.UUID          { return i.v }
func (i LoanID) String() string            { return i.v.String() }
func (i LoanID) IsZero() bool              { return i.v == uuid.UUID{} }

const loanDays = 14

// 図書館は、日付を日本時間で数える。
var libraryTime = time.FixedZone("JST", 9*60*60)

type LentAt struct{ v time.Time }

func NewLentAt(t time.Time) LentAt { return LentAt{t.UTC()} }
func (l LentAt) Value() time.Time  { return l.v }
func (l LentAt) IsZero() bool      { return l.v.IsZero() }

// Due は、貸した日の14日後を返す。
func (l LentAt) Due() Due {
	y, m, d := l.v.In(libraryTime).Date()
	return Due{time.Date(y, m, d+loanDays, 0, 0, 0, 0, time.UTC)}
}

// Due は、返却期限の日付である。
type Due struct{ v time.Time }

func NewDue(t time.Time) Due   { return Due{t} }
func (d Due) Value() time.Time { return d.v }
func (d Due) String() string   { return d.v.Format(time.DateOnly) }
