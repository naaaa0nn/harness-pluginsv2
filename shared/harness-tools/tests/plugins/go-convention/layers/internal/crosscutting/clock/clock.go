package clock

import (
	"example.com/library/internal/shared/vo" // 指摘: clock は、この shared/vo を import しない
	"time"
)

type Clock interface{ Now() time.Time }

var _ vo.UserNo
