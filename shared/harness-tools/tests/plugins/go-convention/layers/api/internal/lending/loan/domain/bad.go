package domain

import (
	bookvo "example.com/library/api/internal/lending/book/domain/vo" // 指摘: domain は、この domain/vo を import しない
	"example.com/library/internal/crosscutting/tx"                   // 指摘: domain は、この tx を import しない
)

var (
	_ tx.Manager
	_ bookvo.Title
)
