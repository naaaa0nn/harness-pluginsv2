package query

import (
	loanvo "example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/internal/crosscutting/tx"
)

type DueLoan struct {
	Loan loanvo.LoanID
	Due  loanvo.Due
}

type MyLoans struct {
	ActiveCount int
	DueSoonest  []DueLoan
}

func NewViewMyLoans(m *tx.ReadManager, loans MyLoansReader) *ViewMyLoans {
	return &ViewMyLoans{tx: m, loans: loans}
}

// Availability は、本が借りられるかを表す。
//
//sumtype:decl
type Availability interface{ sealed() }

type (
	Available struct{}
	LentOut   struct{ Due loanvo.Due }
)

func (Available) sealed() {}
func (LentOut) sealed()   {}
