package log

import (
	"io"
	"log/slog"
)

// New は、JSON の記録を w へ書く logger を作る。
func New(w io.Writer, level slog.Level) *slog.Logger {
	return slog.New(slog.NewJSONHandler(w, &slog.HandlerOptions{Level: level}))
}
