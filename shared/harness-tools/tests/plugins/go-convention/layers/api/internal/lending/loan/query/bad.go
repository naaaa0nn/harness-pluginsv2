package query

import (
	"example.com/library/api/internal/lending/loan/domain"             // 指摘: query は、この domain を import しない
	"example.com/library/api/internal/lending/loan/repository"         // 指摘: query は、この repository を import しない
	"example.com/library/api/internal/lending/loan/repository/sqlcgen" // 指摘: query は、この repository/sqlcgen を import しない
	"example.com/library/internal/crosscutting/tx"                     // 指摘: query は、この tx を import しない
)

var (
	_ domain.Loan
	_ tx.ReadManager
	_ sqlcgen.Row
	_ repository.LoanRepository
)
