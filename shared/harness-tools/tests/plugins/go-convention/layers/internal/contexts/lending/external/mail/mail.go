package mail

import (
	"example.com/library/internal/contexts/lending/domain/loan" // 指摘: external は、この domain/集約 を import しない
	"example.com/library/internal/contexts/lending/usecase/procedure/notify"
	"example.com/library/internal/contracts/notice"
)

var (
	_ loan.LoanRepository
	_ notify.Outbox
	_ notice.Request
)
