package command

import (
	"example.com/library/api/internal/billing/fee/domain/vo" // 指摘: orchestration は、この domain/vo を import しない
)

var _ vo.FeeID
