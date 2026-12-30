package identity

import (
	"example.com/library/api/internal/lending/loan/domain" // 指摘: external は、この domain を import しない
)

var _ domain.Loan
