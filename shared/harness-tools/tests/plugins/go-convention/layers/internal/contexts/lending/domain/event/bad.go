package event

import (
	"example.com/library/internal/contexts/lending/domain/loan"           // 指摘: domain/event は、この domain/集約 を import しない
	loanvo "example.com/library/internal/contexts/lending/domain/loan/vo" // 指摘: domain/event は、この domain/集約/vo を import しない
	"example.com/library/internal/crosscutting/clock"                     // 指摘: domain/event は、この clock を import しない
)

var (
	_ loan.LoanRepository
	_ loanvo.LoanID
	_ clock.Clock
)
