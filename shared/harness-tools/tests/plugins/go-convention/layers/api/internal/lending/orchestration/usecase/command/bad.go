package command

import (
	"example.com/library/api/internal/lending/loan/repository" // 指摘: orchestration は、この repository を import しない
)

var _ repository.LoanRepository
