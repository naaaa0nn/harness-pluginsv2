package query

import (
	"example.com/library/api/internal/lending/loan/domain" // 指摘: usecase/query は、この domain を import しない
	"example.com/library/internal/crosscutting/rdb"        // 指摘: usecase/query は、この rdb を import しない
)

type Leaky struct {
	Loan domain.Loan
}

var _ = rdb.Translate
