package command_test

import (
	"example.com/library/api/internal/lending/loan/query"
	"example.com/library/api/internal/lending/loan/repository"
	"example.com/library/api/internal/lending/loan/repository/builders"
)

var (
	_ = builders.Loan
	_ repository.LoanRepository
	_ query.OverdueQuery
)
