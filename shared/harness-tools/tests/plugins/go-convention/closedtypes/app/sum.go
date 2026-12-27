package app

import "example.com/library/loan"

func hiddenByDefault(l loan.Loan) string {
	switch l.(type) { // golangci-lint: missing cases for Lost
	case loan.OnLoan, loan.Returned:
		return "ある"
	default:
		return "?"
	}
}
