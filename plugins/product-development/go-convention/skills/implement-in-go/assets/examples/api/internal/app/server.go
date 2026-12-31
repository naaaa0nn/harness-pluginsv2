package app

import (
	"log/slog"
	"net/http"
	"time"

	"connectrpc.com/connect"

	"example.com/library/gen/lending/v1/lendingv1connect"
	"example.com/library/internal/crosscutting/log"
)

// 貸出の要求は、ID 一つだけを運ぶ。どの上限も、正しい要求には届かない。
const (
	maxMessageBytes    = 4 << 10
	maxBodyBytes       = 8 << 10
	maxHeaderBytes     = 16 << 10
	headerTimeout      = 5 * time.Second
	requestReadTimeout = 10 * time.Second
)

// newHandler は、本文とメッセージの上限を付けて RPC を登録する。NewMux が返すので、テストも同じ上限を通る。
func newHandler(logger *slog.Logger, service lendingv1connect.LendingServiceHandler, interceptors ...connect.Interceptor) http.Handler {
	mux := http.NewServeMux()
	mux.Handle(lendingv1connect.NewLendingServiceHandler(service,
		connect.WithReadMaxBytes(maxMessageBytes), connect.WithInterceptors(interceptors...)))
	return RecoverPanics(logger, http.MaxBytesHandler(mux, maxBodyBytes))
}

// RecoverPanics は、interceptor に届かない panic を記録し、500 を返す。本文を読む途中の panic は、interceptor が動く前に起きる。
func RecoverPanics(logger *slog.Logger, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		defer func() {
			switch v := recover(); v {
			case nil:
			case http.ErrAbortHandler:
				panic(v) //nolint:forbidigo // 接続を切る合図なので、net/http へ渡す
			default:
				logger.LogAttrs(r.Context(), slog.LevelError, "HTTPの処理中にpanicが起きた", log.CrashAttrs()...)
				w.WriteHeader(http.StatusInternalServerError)
			}
		}()
		next.ServeHTTP(w, r)
	})
}

// NewServer は、読み取りの期限とヘッダーの上限を付ける。本番の run だけが使う。
func NewServer(addr string, h http.Handler) *http.Server {
	return &http.Server{
		Addr:              addr,
		Handler:           h,
		ReadHeaderTimeout: headerTimeout,
		ReadTimeout:       requestReadTimeout,
		MaxHeaderBytes:    maxHeaderBytes,
	}
}
