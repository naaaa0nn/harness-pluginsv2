package clock

import "example.com/library/tools/bridge" // 指摘: clock は、tools の下を import しない

var _ bridge.Lent
