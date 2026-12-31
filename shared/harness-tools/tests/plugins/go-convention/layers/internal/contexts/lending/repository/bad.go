package repository

import (
	"example.com/library/internal/contexts/lending/domain/book"
	"example.com/library/internal/contexts/lending/domain/loan"   // 指摘: repository のファイルは、一つの集約だけを使う
	"example.com/library/internal/contexts/lending/usecase/query" // 指摘: repository は、この usecase/query を import しない
	"example.com/library/internal/crosscutting/tx"                // 指摘: repository は、この tx を import しない
)

var (
	_ query.Overdue
	_ tx.Manager
	_ book.Repository
	_ loan.LoanRepository
)
