package builders

import (
	"example.com/library/api/internal/lending/loan/domain"
	"example.com/library/api/internal/lending/loan/domain/vo"
)

func Loan(id vo.LoanID) domain.Loan { return domain.RestoreOnLoan(id) }
