package query

import (
	"example.com/library/api/internal/lending/loan/domain" // 指摘: usecase/query は、この domain を import しない
	"example.com/library/internal/crosscutting/tx"         // 指摘: usecase/query は、この tx を import しない
)

type Leaky struct {
	Loan domain.Loan
	txm  tx.Manager
}
