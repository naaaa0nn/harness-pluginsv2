package command

import (
	"example.com/library/internal/contexts/lending/domain/book"
	"example.com/library/internal/contexts/lending/domain/loan"               // 指摘: usecase/command のファイルは、一つの集約だけを使う。book と loan を一緒に使う操作は usecase/orchestration に置く
	"example.com/library/internal/contexts/lending/query"                     // 指摘: usecase/command は、この query を import しない
	"example.com/library/internal/contexts/lending/repository"                // 指摘: usecase/command は、この repository を import しない
	"example.com/library/internal/contexts/lending/repository/builders"       // 指摘: usecase/command は、この テストの置き場 を import しない
	"example.com/library/internal/contexts/lending/repository/sqlcgen"        // 指摘: usecase/command は、この repository/sqlcgen を import しない
	readusecase "example.com/library/internal/contexts/lending/usecase/query" // 指摘: usecase/command は、この usecase/query を import しない
	"example.com/library/internal/crosscutting/log"                           // 指摘: usecase/command は、この log を import しない
)

var (
	_ readusecase.Overdue
	_ query.OverdueQuery
	_ repository.LoanRepository
	_ = builders.Loan
	_ book.Repository
	_ loan.LoanRepository
	_ sqlcgen.Row
	_ log.Operation
)
