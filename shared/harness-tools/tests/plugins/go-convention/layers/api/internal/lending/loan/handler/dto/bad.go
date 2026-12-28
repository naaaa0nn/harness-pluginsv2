package dto

import (
	"example.com/library/api/internal/lending/loan/domain" // 指摘: handler/dto は、この domain を import しない
	"example.com/library/internal/crosscutting/clock"      // 指摘: handler/dto は、この clock を import しない
	"example.com/library/internal/crosscutting/log"        // 指摘: handler/dto は、この log を import しない
)

type impure struct {
	loan  domain.Loan
	clock clock.Clock
	op    log.Operation
}
