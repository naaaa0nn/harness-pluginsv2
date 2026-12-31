package command_test

import (
	"example.com/library/internal/contexts/lending/query"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/repository/builders"
)

var (
	_ = builders.Loan
	_ repository.LoanRepository
	_ query.OverdueQuery
)
