package loan

import (
	bookvo "example.com/library/internal/contexts/lending/domain/book/vo" // 指摘: domain/集約 は、この domain/集約/vo を import しない
	"example.com/library/internal/crosscutting/tx"                        // 指摘: domain/集約 は、この tx を import しない
)

var (
	_ tx.Manager
	_ bookvo.Title
)
