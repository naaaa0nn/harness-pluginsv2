package handler

import (
	"example.com/library/api/internal/external/identity"       // 指摘: handler は、この external を import しない
	"example.com/library/api/internal/lending/loan/domain"     // 指摘: handler は、この domain を import しない
	"example.com/library/api/internal/lending/loan/query"      // 指摘: handler は、この query を import しない
	"example.com/library/api/internal/lending/loan/repository" // 指摘: handler は、この repository を import しない
)

type direct struct {
	loans domain.LoanRepository
	repo  repository.LoanRepository
	reads query.OverdueQuery
	auth  identity.Verifier
}
