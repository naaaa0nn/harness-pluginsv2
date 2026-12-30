package dto

import (
	"example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/api/internal/lending/loan/usecase/query"
	"example.com/library/gen/lendingv1"
)

func LoanToLoanID(msg lendingv1.Loan) (vo.LoanID, error) { return vo.NewLoanID(msg.ID) }

func OverdueToLoan(o query.Overdue) lendingv1.Loan { return lendingv1.Loan{ID: o.ID.Value()} }
