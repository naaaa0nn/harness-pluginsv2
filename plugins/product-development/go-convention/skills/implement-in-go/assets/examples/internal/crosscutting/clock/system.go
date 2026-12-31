package clock

import "time"

// System は、実際の時刻を返す。
type System struct{}

func NewSystem() System { return System{} }

func (System) Now() time.Time { return time.Now().UTC() }
