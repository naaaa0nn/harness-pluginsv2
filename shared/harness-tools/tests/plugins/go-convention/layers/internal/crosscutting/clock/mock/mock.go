// Package mock は、時計の mock である。
package mock

import (
	"example.com/library/internal/contexts/lending/domain/vo" // 指摘: テストの置き場 は、この domain/vo を import しない
	"example.com/library/internal/crosscutting/errors"
)

var (
	_ vo.UserID
	_ errors.Error
)
