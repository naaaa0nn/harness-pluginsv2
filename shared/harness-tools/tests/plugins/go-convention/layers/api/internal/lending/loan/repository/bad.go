package repository

import (
	"example.com/library/api/internal/lending/book/domain"        // 指摘: repository は、この domain を import しない
	"example.com/library/api/internal/lending/loan/usecase/query" // 指摘: repository は、この usecase/query を import しない
	"example.com/library/internal/crosscutting/tx"                // 指摘: repository は、この tx を import しない
)

var (
	_ query.Overdue
	_ tx.Manager
	_ domain.Repository
)
