package lending

import (
	feevo "example.com/library/internal/contexts/billing/domain/fee/vo" // 指摘: コンテキスト lending は、別のコンテキスト billing のコードを使わない
	"example.com/library/internal/contexts/lending/domain/loan"         // 指摘: handler は、この domain/集約 を import しない
	"example.com/library/internal/contexts/lending/query"               // 指摘: handler は、この query を import しない
	"example.com/library/internal/contexts/lending/repository"          // 指摘: handler は、この repository を import しない
)

type direct struct {
	loans loan.LoanRepository
	repo  repository.LoanRepository
	reads query.OverdueQuery
	fee   feevo.FeeID
}
