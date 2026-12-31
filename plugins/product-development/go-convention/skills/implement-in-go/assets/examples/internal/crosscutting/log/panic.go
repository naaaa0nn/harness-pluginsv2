package log

import (
	"log/slog"
	"runtime"
	"strings"
)

// CrashAttrs は、起きた panic の場所を返す。recover した defer の中で呼ぶ。panic の値は、秘密が混ざりうるので返さない。
func CrashAttrs() []slog.Attr {
	pcs := make([]uintptr, 32)
	frames := runtime.CallersFrames(pcs[:runtime.Callers(1, pcs)])
	unwinding := false
	for {
		frame, more := frames.Next()
		if unwinding && !strings.HasPrefix(frame.Function, "runtime.") {
			return []slog.Attr{slog.Bool("panic", true), slog.String("panic_function", frame.Function), slog.Int("panic_line", frame.Line)}
		}
		unwinding = unwinding || frame.Function == "runtime.gopanic"
		if !more {
			return []slog.Attr{slog.Bool("panic", true)}
		}
	}
}
