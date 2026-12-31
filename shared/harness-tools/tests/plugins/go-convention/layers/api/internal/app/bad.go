package app

import (
	"example.com/library/internal/contexts/lending/repository/builders" // 指摘: app は、この テストの置き場 を import しない
)

var _ = builders.Loan
