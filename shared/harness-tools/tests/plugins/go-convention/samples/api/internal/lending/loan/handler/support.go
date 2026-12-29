// Package handler は、貸出の入口である。
package handler

import (
	"context"

	"connectrpc.com/connect"

	"example.com/library/api/internal/lending/loan/usecase/command"
	loanv1 "example.com/library/gen/lending/v1"
	"example.com/library/internal/crosscutting/clock"
	"example.com/library/internal/crosscutting/errors"
)

type LoanServer struct {
	borrowBook *command.BorrowBook
	clock      clock.Clock
}

func NewLoanServer(borrowBook *command.BorrowBook, c clock.Clock) *LoanServer {
	return &LoanServer{borrowBook: borrowBook, clock: c}
}

func (s *LoanServer) ReturnBook(context.Context, *connect.Request[loanv1.ReturnBookRequest]) (*connect.Response[loanv1.ReturnBookResponse], error) {
	return nil, errors.ErrInternal
}

var ErrPolicyMissing = errors.Define(errors.ErrInternal, "policy_missing", "手続きの方針が無い")

type policy struct{ v string }

var (
	requireRegisteredUser = policy{"registered_user"}
	requireStaff          = policy{"staff"}
)

// Policy は、手続きが求める主体を返す。表に無ければ false を返す。
func Policy(procedure string) (policy, bool) {
	p, ok := policies[procedure]
	return p, ok && p != requireStaff
}
