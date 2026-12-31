package notify

import (
	"example.com/library/internal/contexts/lending/domain/loan"   // 指摘: usecase/procedure は、この domain/集約 を import しない
	"example.com/library/internal/contexts/lending/usecase/query" // 指摘: usecase/procedure は、この usecase/query を import しない
)

var (
	_ loan.LoanRepository
	_ query.Overdue
)
