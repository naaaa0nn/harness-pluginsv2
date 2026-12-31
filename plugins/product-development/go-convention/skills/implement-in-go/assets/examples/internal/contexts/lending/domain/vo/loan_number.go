package vo

import "example.com/library/internal/crosscutting/errors"

var ErrMalformedLoanNumber = errors.Define(errors.ErrInvalidInput, "loan_number_malformed", "貸出の番号が1より小さい")

// LoanNumber は、その蔵書の何回目の貸出かである。1から始まる。
type LoanNumber struct{ n int }

func NewLoanNumber(n int) (LoanNumber, error) {
	if n < 1 {
		return LoanNumber{}, ErrMalformedLoanNumber
	}
	return LoanNumber{n}, nil
}

func FirstLoanNumber() LoanNumber     { return LoanNumber{1} }
func (n LoanNumber) Value() int       { return n.n }
func (n LoanNumber) Next() LoanNumber { return LoanNumber{n.n + 1} }
