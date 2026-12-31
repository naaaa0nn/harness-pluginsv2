// Package command は、貸出を変える。
package command

import (
	"context"
	"log/slog" // lint: 記録せずに返す
	"time"

	"github.com/jackc/pgx/v5" // lint: usecase は DB をリポジトリかクエリサービスの interface 越しに使う
)

// Borrow は、本を貸す。
type Borrow struct {
	ctx    context.Context // lint: struct that contains a context.Context field
	conn   *pgx.Conn
	logger *slog.Logger
}

// Execute は、貸出を一件作る。
func (b Borrow) Execute(at time.Time) (time.Time, error) {
	b.logger.InfoContext(b.ctx, "貸した")
	if err := b.conn.Ping(b.ctx); err != nil {
		return time.Time{}, err
	}
	now := time.Now() // lint: clock.Clock
	return now.Add(at.Sub(now)), nil
}
