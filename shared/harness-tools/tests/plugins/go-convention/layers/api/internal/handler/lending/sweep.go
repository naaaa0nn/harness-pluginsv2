package lending

import "example.com/library/internal/crosscutting/clock"

// Sweep は、延滞を一巡する入口である。全件の対象を決める基準の時刻を、開始時に取る。
type Sweep struct {
	clock clock.Clock
}
