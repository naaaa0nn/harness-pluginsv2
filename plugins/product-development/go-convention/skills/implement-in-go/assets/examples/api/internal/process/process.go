// Package process は、停止の合図まで動かし、結果を一度だけ記録して、終了コードを決める。
package process

import (
	"context"
	"log/slog"

	"example.com/library/internal/crosscutting/failure"
)

// Exit は、終了コードを返す。停止の合図の後に失敗したなら、失敗として記録する。
func Exit(ctx context.Context, logger *slog.Logger, err error) int {
	if err == nil {
		logger.LogAttrs(ctx, slog.LevelInfo, "停止した")
		return 0
	}
	f := failure.Of(err)
	logger.LogAttrs(ctx, f.Level(failure.GaveUp), "動かし続けられない", f.Attrs()...)
	return 1
}
