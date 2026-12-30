package app

import (
	"example.com/library/api/internal/lending/loan/repository/builders" // 指摘: app は、この テストの置き場 を import しない
)

var _ = builders.Loan
