// Package orchestration は、二つ以上の集約を使う usecase である。
package orchestration

import (
	"log/slog" // lint: 記録せずに返す
)

// Lend は、利用者に確かめてから、本を貸す。
type Lend struct {
	logger *slog.Logger
}

// Execute は、貸す。
func (l Lend) Execute() { l.logger.Info("貸した") }
