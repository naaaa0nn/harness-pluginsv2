package app

import (
	"example.com/library/api/internal/handler/lending"
	"example.com/library/internal/contexts/billing/domain/fee"
	"example.com/library/internal/contexts/lending/query"
	"example.com/library/internal/contexts/lending/repository"
)

var (
	_ repository.LoanRepository
	_ query.OverdueQuery
	_ lending.ReturnBook
	_ fee.Repository
)
