package dto

import (
	"example.com/library/gen/lendingv1"
	"example.com/library/internal/contexts/lending/domain/loan/vo"
	"example.com/library/internal/contexts/lending/usecase/query"
)

func LoanToLoanID(msg lendingv1.Loan) (vo.LoanID, error) { return vo.NewLoanID(msg.ID) }

func OverdueToLoan(o query.Overdue) lendingv1.Loan { return lendingv1.Loan{ID: o.ID.Value()} }
