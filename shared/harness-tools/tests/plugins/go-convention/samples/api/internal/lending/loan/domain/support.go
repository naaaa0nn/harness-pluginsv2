package domain

import (
	"context"

	loanvo "example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/shared/vo"
)

var (
	ErrBookOnLoan      = errors.Define(errors.ErrPrecondition, "book_on_loan", "貸出中の本を借りる")
	ErrLoanLimit       = errors.Define(errors.ErrPrecondition, "loan_limit", "貸出上限に達した")
	ErrOverdueLoan     = errors.Define(errors.ErrPrecondition, "overdue_loan", "延滞がある")
	ErrAlreadyReturned = errors.Define(errors.ErrPrecondition, "already_returned", "返却済み")
)

const loanLimit = 5

// LoanRepository は、貸出の永続化ポートである。
type LoanRepository interface {
	FindBorrower(ctx context.Context, user vo.UserID, book vo.BookID) (Borrower, error)
	FindLoan(ctx context.Context, id loanvo.LoanID) (Loan, error)
	ApplyLent(ctx context.Context, evt Lent) error
	ApplyReturned(ctx context.Context, evt Returned) error
}

type Lent struct {
	id      loanvo.LoanID
	user    vo.UserID
	book    vo.BookID
	at      loanvo.LentAt
	due     loanvo.Due
	version loanvo.Version
}

func (e Lent) LoanID() loanvo.LoanID   { return e.id }
func (e Lent) User() vo.UserID         { return e.user }
func (e Lent) Book() vo.BookID         { return e.book }
func (e Lent) LentAt() loanvo.LentAt   { return e.at }
func (e Lent) Due() loanvo.Due         { return e.due }
func (e Lent) Version() loanvo.Version { return e.version }

type Returned struct {
	id      loanvo.LoanID
	version loanvo.Version
}

func newReturnedEvent(id loanvo.LoanID, version loanvo.Version) Returned {
	return Returned{id: id, version: version.Next()}
}

func (e Returned) LoanID() loanvo.LoanID   { return e.id }
func (e Returned) Version() loanvo.Version { return e.version }

type BorrowResult struct {
	Next  Loan
	Event Lent
}

type ReturnResult struct {
	Next  Loan
	Event Returned
}

// Borrower は、本を借りようとしている利用者である。
type Borrower struct {
	user     vo.UserID
	book     vo.BookID
	standing loanvo.Standing
}

func NewBorrower(user vo.UserID, book vo.BookID, standing loanvo.Standing) Borrower {
	return Borrower{user: user, book: book, standing: standing}
}

func (b Borrower) Borrow(id loanvo.LoanID, at loanvo.LentAt, calendar loanvo.LibraryCalendar) (BorrowResult, error) {
	if b.standing.Overdue() == loanvo.HasOverdue {
		return BorrowResult{}, ErrOverdueLoan
	}
	if b.standing.Lent().Value() >= loanLimit {
		return BorrowResult{}, ErrLoanLimit
	}
	version, due := loanvo.NewVersion(1), calendar.DueFor(at)
	return BorrowResult{
		Next:  onLoan{id: id, version: version},
		Event: Lent{id: id, user: b.user, book: b.book, at: at, due: due, version: version},
	}, nil
}

type onLoan struct {
	id      loanvo.LoanID
	version loanvo.Version
}

type overdue struct{ loan onLoan }

type returned struct{ id loanvo.LoanID }

func newReturned(id loanvo.LoanID) returned { return returned{id: id} }

func (l overdue) Return() (ReturnResult, error) { return l.loan.Return() }

func (onLoan) sealed()   {}
func (overdue) sealed()  {}
func (returned) sealed() {}

func RestoreOnLoan(id loanvo.LoanID, _ loanvo.Due, version loanvo.Version) (Loan, error) {
	return onLoan{id: id, version: version}, nil
}

func RestoreOverdue(id loanvo.LoanID, version loanvo.Version) (Loan, error) {
	return overdue{loan: onLoan{id: id, version: version}}, nil
}

func RestoreReturned(id loanvo.LoanID) (Loan, error) { return newReturned(id), nil }
