// Package handler は、貸出の入口である。
package lending

import (
	"log/slog"
	"reflect"
	"strconv"
)

// Name は、外の列挙を、知らない値を拒んで変換する。
func Name(k reflect.Kind) (string, bool) {
	switch k {
	case reflect.String:
		return "文字列", true
	default:
		return "", false
	}
}

// Missed は、外の列挙の残りを黙って通す。
func Missed(l slog.Level) string {
	switch l { // lint: missing cases
	case slog.LevelInfo:
		return "情報"
	}
	return ""
}

// Number は、数として読めるかを答える。読めないこと自体が答えである。
func Number(s string) (bool, error) {
	if _, err := strconv.Atoi(s); err != nil {
		return false, nil
	}
	return true, nil
}

// Forced は、理由を書かずに検査を外している。
func Forced(v any) string {
	// lint-next: should provide explanation
	return v.(string) //nolint:errcheck
}

// Explained は、理由を書いて検査を外している。
func Explained(v any) string {
	return v.(string) //nolint:errcheck // 呼び手が文字列だけを渡す
}
