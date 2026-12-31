// Package event は、二つ以上の集約が読む業務イベントの見本である。
package event

import (
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/crosscutting/errors"
	sharedvo "example.com/library/internal/shared/vo"
)

type Lent struct {
	User   vo.UserID
	Member sharedvo.MemberID
}

var _ errors.Error
