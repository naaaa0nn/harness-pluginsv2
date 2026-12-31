package app_test

import (
	"bytes"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"

	"example.com/library/api/internal/app"
)

func TestRecoverPanics(t *testing.T) {
	t.Parallel()
	const secret = "private-log-marker"
	tests := []struct {
		id, name, description string
		value                 any // 起きる panic の値。nil なら起きない
		wantStatus            int
		wantLines             int
		wantPanic             any // net/http へ渡す panic
	}{
		{
			id: "e4c801", name: "panic が起きたら、500 を返して一行記録する",
			description: `Given: 本文を読む途中で panic が起きる
When: 要求を受ける
Then: 500 を返し、起きた場所を一行記録し、panic の値は含めない`,
			value: secret, wantStatus: http.StatusInternalServerError, wantLines: 1,
		},
		{
			id: "e4c802", name: "接続を切る合図は、記録せずに net/http へ渡す",
			description: `Given: 処理が、接続を切る合図の panic を起こす
When: 要求を受ける
Then: 同じ panic が外へ伝わり、記録は無い`,
			value: http.ErrAbortHandler, wantStatus: http.StatusOK, wantPanic: http.ErrAbortHandler,
		},
		{
			id: "e4c803", name: "panic が無ければ、応答を変えない",
			description: `Given: 処理が 204 を返す
When: 要求を受ける
Then: 204 のまま返し、記録は無い`,
			wantStatus: http.StatusNoContent,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			var out bytes.Buffer
			sut := app.RecoverPanics(slog.New(slog.NewJSONHandler(&out, nil)), http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
				if tt.value != nil {
					panic(tt.value)
				}
				w.WriteHeader(http.StatusNoContent)
			}))
			rec := httptest.NewRecorder()
			call := func() {
				sut.ServeHTTP(rec, httptest.NewRequestWithContext(t.Context(), http.MethodPost, "/", nil))
			}
			if tt.wantPanic != nil {
				assert.PanicsWithValue(t, tt.wantPanic, call)
			} else {
				call()
			}
			assert.Equal(t, tt.wantStatus, rec.Code)
			assert.Equal(t, tt.wantLines, strings.Count(out.String(), "\n"))
			assert.Equal(t, tt.wantLines == 1, strings.Contains(out.String(), "TestRecoverPanics"), out.String())
			assert.NotContains(t, out.String(), secret)
		})
	}
}

func TestNewServer(t *testing.T) {
	t.Parallel()
	server := app.NewServer("127.0.0.1:0", http.NotFoundHandler())
	tests := []struct {
		id, name, description string
		limit                 time.Duration
	}{
		{
			id: "e4c804", name: "ヘッダーを送り終えない相手を、いつまでも待たない",
			description: `Given: 本番と同じサーバー
When: ヘッダーを読む期限を見る
Then: 期限がある。無いと、遅い相手が接続を占有し続ける`,
			limit: server.ReadHeaderTimeout,
		},
		{
			id: "e4c805", name: "本文を送り終えない相手を、いつまでも待たない",
			description: `Given: 本番と同じサーバー
When: 要求全体を読む期限を見る
Then: 期限がある`,
			limit: server.ReadTimeout,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			assert.Positive(t, tt.limit)
		})
	}
}
