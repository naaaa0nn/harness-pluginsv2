package lending_test

import (
	"context"
	"encoding/json/v2"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/types/known/wrapperspb"
)

func TestWithReadMaxBytes(t *testing.T) {
	const maxMessageBytes = 64
	t.Parallel()
	tests := []struct {
		id, name, description string
		payloadBytes          int
		wantCode              connect.Code
	}{
		{
			id:   "52fc2b",
			name: "上限を超えた未認証リクエスト",
			description: `Given: Connect のメッセージ上限が64バイトである
When: 64バイトの文字列を JSON にして認証情報なしで送る
Then: 認証と RPC の実装に届かず ResourceExhausted が返る`,
			payloadBytes: maxMessageBytes,
			wantCode:     connect.CodeResourceExhausted,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			authCalled := false
			auth := connect.UnaryInterceptorFunc(func(_ connect.UnaryFunc) connect.UnaryFunc {
				return func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
					authCalled = true
					return nil, connect.NewError(connect.CodeUnauthenticated, fmt.Errorf("missing credentials"))
				}
			})
			handler := connect.NewUnaryHandler("/test.Service/Call",
				func(context.Context, *connect.Request[wrapperspb.StringValue]) (*connect.Response[wrapperspb.StringValue], error) {
					t.Error("拒否されたリクエストが RPC の実装に届いた")
					return nil, connect.NewError(connect.CodeInternal, nil)
				},
				connect.WithReadMaxBytes(maxMessageBytes), connect.WithInterceptors(auth),
			)
			body := strings.NewReader(`"` + strings.Repeat("x", tt.payloadBytes) + `"`)
			req := httptest.NewRequestWithContext(t.Context(), http.MethodPost, "/test.Service/Call", body)
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("Connect-Protocol-Version", "1")
			rec := httptest.NewRecorder()
			http.MaxBytesHandler(handler, 1024).ServeHTTP(rec, req)

			var response struct {
				Code string `json:"code"`
			}
			if err := json.Unmarshal(rec.Body.Bytes(), &response); err != nil {
				t.Fatal(err)
			}
			if response.Code != tt.wantCode.String() || authCalled {
				t.Fatal("本文の上限超過を認証前に拒否できなかった")
			}
		})
	}
}
