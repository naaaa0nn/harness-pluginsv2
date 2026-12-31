package dto

import (
	"example.com/library/internal/contexts/lending/domain/loan" // 指摘: handler/dto は、この domain/集約 を import しない
	"example.com/library/internal/crosscutting/clock"           // 指摘: handler/dto は、この clock を import しない
	"example.com/library/internal/crosscutting/log"             // 指摘: handler/dto は、この log を import しない
)

type impure struct {
	loan  loan.Loan
	clock clock.Clock
	op    log.Operation
}
