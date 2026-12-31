package loan

import (
	"context"
	loanvo "example.com/library/internal/contexts/lending/domain/loan/vo"
	"example.com/library/internal/contexts/lending/domain/vo"
)

// LoanRepository は、リポジトリの interfaceである。
type LoanRepository interface {
	FindByID(ctx context.Context, id loanvo.LoanID) (Loan, error)
	FindBorrower(ctx context.Context, user vo.UserID) (Borrower, error)
	ApplyReturned(ctx context.Context, evt Returned) error
}

//sumtype:decl
type Loan interface {
	Return() (ReturnResult, error)
	sealed()
}

type onLoan struct{ id loanvo.LoanID }

func (onLoan) sealed() {}

func (l onLoan) Return() (ReturnResult, error) {
	return ReturnResult{Next: l, Event: Returned{ID: l.id}}, nil
}

func RestoreOnLoan(id loanvo.LoanID) Loan { return onLoan{id} }

type ReturnResult struct {
	Next  Loan
	Event Returned
}

type Returned struct{ ID loanvo.LoanID }

type Borrower struct{ user vo.UserID }

func NewBorrower(user vo.UserID) Borrower { return Borrower{user} }

func (b Borrower) Borrow(id loanvo.LoanID) (Loan, error) { return onLoan{id}, nil }
