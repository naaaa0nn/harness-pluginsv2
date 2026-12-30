// Package process は、結果を記録して終了コードを決める。
package process

import (
	"context"
	"log/slog"
)

func Exit(ctx context.Context, logger *slog.Logger, stopRequested bool, err error) int {
	if err == nil || stopRequested {
		logger.LogAttrs(ctx, slog.LevelInfo, "停止した")
		return 0
	}
	logger.LogAttrs(ctx, slog.LevelError, "動かし続けられない")
	return 1
}
