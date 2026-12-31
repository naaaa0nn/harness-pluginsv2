package clock

import (
	"time"
)

// Clock は、現在時刻を返す。本番の System は UTC で返す。
type Clock interface {
	Now() time.Time
}
