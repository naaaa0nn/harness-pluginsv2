package vo

import (
	"example.com/library/internal/crosscutting/errors"
)

type LoanID struct{ v string }

func NewLoanID(v string) (LoanID, error) {
	if v == "" {
		return LoanID{}, ErrLoanID
	}
	return LoanID{v}, nil
}

func (id LoanID) Value() string { return id.v }

// Status は、状態を表す値である。sum type だが、集約ではない。
//
//sumtype:decl
type Status interface{ status() }

type Lent struct{}

func (Lent) status() {}

var ErrLoanID = errors.Define("貸出の識別子が空")
