package orchestration

import (
	"example.com/library/internal/contexts/billing/domain/fee"          // 指摘: コンテキスト lending は、別のコンテキスト billing のコードを使わない
	feevo "example.com/library/internal/contexts/billing/domain/fee/vo" // 指摘: コンテキスト lending は、別のコンテキスト billing のコードを使わない
	"example.com/library/internal/contexts/lending/repository"          // 指摘: usecase/orchestration は、この repository を import しない
)

var (
	_ repository.LoanRepository
	_ fee.Repository
	_ feevo.FeeID
)
