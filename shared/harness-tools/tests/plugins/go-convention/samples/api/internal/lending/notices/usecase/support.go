package usecase

import "example.com/library/internal/crosscutting/tx"

var (
	claimTxOptions  = tx.Options{Isolation: tx.ReadCommitted}
	recordTxOptions = tx.Options{Isolation: tx.ReadCommitted}
)
