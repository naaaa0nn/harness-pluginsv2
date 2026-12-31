package process_test

import (
	"bytes"
	"context"
	"log/slog"
	"net"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/api/internal/process"
	"example.com/library/internal/crosscutting/errors"
)

func TestExit(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		err                   error
		want                  int
		wantLevel             string
	}{
		{
			id: "5c1e01", name: "合図で止まったら、0 で終わる",
			description: `Given: 失敗せずに止まった
When: 終了コードを決める
Then: 0 を返し、INFO を一行残す`,
			wantLevel: "INFO",
		},
		{
			id: "5c1e02", name: "動かし続けられなければ、1 で終わる",
			description: `Given: DB に届かず止まった
When: 終了コードを決める
Then: 1 を返し、ERROR を一行残す`,
			err: errors.ErrUnavailable, want: 1, wantLevel: "ERROR",
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			var out bytes.Buffer
			got := process.Exit(t.Context(), slog.New(slog.NewJSONHandler(&out, nil)), tt.err)
			assert.Equal(t, tt.want, got)
			assert.Equal(t, 1, strings.Count(out.String(), "\n"))
			assert.Contains(t, out.String(), `"level":"`+tt.wantLevel+`"`)
		})
	}
}

func TestServe(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		want                  int // 処理中だった要求への応答
	}{
		{
			id: "5c1e03", name: "停止の合図の後も、処理中の要求には答える",
			description: `Given: 処理中の要求が一件ある
When: 停止の合図が届いてから、処理が終わる
Then: 要求は成功し、Serve も失敗せずに終わる`,
			want: http.StatusNoContent,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			ctx, stop := context.WithCancel(t.Context())
			defer stop()
			listening, arrived, finish := make(chan string, 1), make(chan struct{}), make(chan struct{})
			stopping := make(chan struct{})
			server := &http.Server{
				Addr:              "127.0.0.1:0",
				ReadHeaderTimeout: 5 * time.Second,
				BaseContext: func(l net.Listener) context.Context {
					listening <- l.Addr().String()
					return context.WithoutCancel(ctx)
				},
				Handler: http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
					close(arrived)
					<-finish
					w.WriteHeader(tt.want)
				}),
			}
			server.RegisterOnShutdown(func() { close(stopping) })
			served := make(chan error, 1)
			go func() { served <- process.Serve(ctx, server) }()

			type answer struct {
				status int
				err    error
			}
			answered := make(chan answer, 1)
			url := "http://" + <-listening
			go func() {
				req, err := http.NewRequestWithContext(context.WithoutCancel(ctx), http.MethodGet, url, nil)
				if err != nil {
					answered <- answer{err: err}
					return
				}
				res, err := http.DefaultClient.Do(req)
				if err != nil {
					answered <- answer{err: err}
					return
				}
				answered <- answer{status: res.StatusCode, err: res.Body.Close()}
			}()
			<-arrived
			stop()
			<-stopping // Shutdown が始まってから、処理を終わらせる
			close(finish)

			got := <-answered
			require.NoError(t, got.err)
			assert.Equal(t, tt.want, got.status)
			require.NoError(t, <-served)
		})
	}
}
