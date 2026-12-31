package builders

import (
	"example.com/library/internal/contexts/lending/domain/loan"
	"example.com/library/internal/contexts/lending/domain/loan/vo"
)

func Loan(id vo.LoanID) loan.Loan { return loan.RestoreOnLoan(id) }
