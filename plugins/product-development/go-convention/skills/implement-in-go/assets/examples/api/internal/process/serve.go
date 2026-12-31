package process

import (
	"context"
	"net/http"
	"time"
)

const shutdownTimeout = 20 * time.Second

// Serve は、停止の合図まで要求を受ける。合図の後は新しい要求を受けず、処理中の要求が終わるのを待つ。
func Serve(ctx context.Context, server *http.Server) error {
	failed := make(chan error, 1)
	go func() { failed <- server.ListenAndServe() }()
	select {
	case err := <-failed: // 起動できないか、合図なしに止まった
		return err
	case <-ctx.Done():
	}
	stopping, cancel := context.WithTimeout(context.WithoutCancel(ctx), shutdownTimeout)
	defer cancel()
	return server.Shutdown(stopping)
}
