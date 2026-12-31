package vo

import (
	"uuid"

	"example.com/library/internal/crosscutting/errors"
)

var ErrMalformedLoanID = errors.Define(errors.ErrInvalidInput, "loan_id_malformed", "貸出の ID の形式が不正")

// LoanID は、一回の貸出の ID である。
type LoanID struct{ v uuid.UUID }

func NewLoanIDFromUUID(u uuid.UUID) LoanID { return LoanID{u} }
func (l LoanID) Value() uuid.UUID          { return l.v }

// ParseLoanID は、全部がゼロの UUID も断る。値を入れ忘れた要求だからである。
func ParseLoanID(s string) (LoanID, error) {
	u, err := uuid.Parse(s)
	if err != nil || u == (uuid.UUID{}) {
		return LoanID{}, ErrMalformedLoanID
	}
	return LoanID{u}, nil
}
