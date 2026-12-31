// Package mock は、手順が定義した interface の mock である。
package mock

import (
	"example.com/library/internal/contexts/billing/domain/fee" // 指摘: コンテキスト lending は、別のコンテキスト billing のコードを使わない
	"example.com/library/internal/contexts/lending/domain/loan"
	"example.com/library/internal/contexts/lending/usecase/procedure/notify"
)

var (
	_ notify.Outbox
	_ loan.LoanRepository
	_ fee.Repository
)
