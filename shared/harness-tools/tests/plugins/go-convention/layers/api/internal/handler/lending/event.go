package lending

import "example.com/library/internal/contexts/lending/domain/event" // 指摘: handler は、この domain/event を import しない

var _ event.Lent
