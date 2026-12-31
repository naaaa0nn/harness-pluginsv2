package integrationtest

import (
	"example.com/library/internal/contexts/lending/domain/vo" // 指摘: テストの置き場 は、この domain/vo を import しない
)

var _ vo.UserID
