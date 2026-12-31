package query

import (
	"example.com/library/internal/contexts/lending/domain/loan"        // 指摘: query は、この domain/集約 を import しない
	"example.com/library/internal/contexts/lending/repository"         // 指摘: query は、この repository を import しない
	"example.com/library/internal/contexts/lending/repository/sqlcgen" // 指摘: query は、この repository/sqlcgen を import しない
	"example.com/library/internal/crosscutting/tx"                     // 指摘: query は、この tx を import しない
)

var (
	_ loan.Loan
	_ tx.ReadManager
	_ sqlcgen.Row
	_ repository.LoanRepository
)
