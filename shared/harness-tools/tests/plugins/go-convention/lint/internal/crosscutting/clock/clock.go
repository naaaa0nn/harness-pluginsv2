// Package clock は、時刻を返す。
package clock

import "time"

// Now は、現在時刻を返す。
func Now() time.Time { return time.Now().UTC() }
