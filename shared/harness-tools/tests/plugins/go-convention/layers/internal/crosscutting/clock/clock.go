package clock

import (
	"time"

	"example.com/library/internal/contexts/lending/domain/vo" // 指摘: clock は、この domain/vo を import しない
)

type Clock interface{ Now() time.Time }

var _ vo.UserID
