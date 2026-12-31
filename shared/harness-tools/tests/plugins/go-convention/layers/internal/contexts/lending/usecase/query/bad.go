package query

import (
	"example.com/library/internal/contexts/lending/domain/loan" // 指摘: usecase/query は、この domain/集約 を import しない
	"example.com/library/internal/crosscutting/rdb"             // 指摘: usecase/query は、この rdb を import しない
)

type Leaky struct {
	Loan loan.Loan
}

var _ = rdb.Translate
