package command

import (
	"example.com/library/api/internal/lending/book/domain"                    // 指摘: usecase/command は、この domain を import しない
	"example.com/library/api/internal/lending/loan/query"                     // 指摘: usecase/command は、この query を import しない
	"example.com/library/api/internal/lending/loan/repository"                // 指摘: usecase/command は、この repository を import しない
	"example.com/library/api/internal/lending/loan/repository/builders"       // 指摘: usecase/command は、この テストの置き場 を import しない
	"example.com/library/api/internal/lending/loan/repository/sqlcgen"        // 指摘: usecase/command は、この repository/sqlcgen を import しない
	readusecase "example.com/library/api/internal/lending/loan/usecase/query" // 指摘: usecase/command は、この usecase/query を import しない
	"example.com/library/internal/crosscutting/clock"                         // 指摘: usecase/command は、この clock を import しない
)

var (
	_ readusecase.Overdue
	_ query.OverdueQuery
	_ repository.LoanRepository
	_ = builders.Loan
	_ domain.Repository
	_ sqlcgen.Row
	_ clock.Clock
)
