package app

import (
	"example.com/library/api/internal/external/identity"
	"example.com/library/api/internal/lending/loan/handler"
	"example.com/library/api/internal/lending/loan/query"
	"example.com/library/api/internal/lending/loan/repository"
)

var (
	_ repository.LoanRepository
	_ query.OverdueQuery
	_ handler.ReturnBook
	_ identity.Verifier
)
