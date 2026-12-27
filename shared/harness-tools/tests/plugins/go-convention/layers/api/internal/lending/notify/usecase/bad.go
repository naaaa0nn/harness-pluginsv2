package usecase

import (
	"example.com/library/api/internal/lending/loan/usecase/command" // 指摘: usecase は、この usecase/command を import しない
)

var _ command.ReturnBook
