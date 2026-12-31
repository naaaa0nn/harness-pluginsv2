package command

import "example.com/library/internal/contexts/lending/domain/event" // 指摘: usecase/command は、この domain/event を import しない

var _ event.Lent
