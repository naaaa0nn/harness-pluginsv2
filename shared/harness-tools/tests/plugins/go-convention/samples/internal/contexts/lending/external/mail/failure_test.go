package mail_test

import (
	"context"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"

	"example.com/library/internal/contexts/lending/external/mail"
	"example.com/library/internal/crosscutting/errors"
)

func TestSendFailure(t *testing.T) {
	t.Parallel()
	hang := func(_ http.ResponseWriter, r *http.Request) {
		if _, err := io.Copy(io.Discard, r.Body); err != nil { // 読み切らないと、サーバーが切断に気づかない
			return
		}
		<-r.Context().Done()
	}
	cut := func(w http.ResponseWriter, _ *http.Request) {
		if conn, _, err := http.NewResponseController(w).Hijack(); err == nil {
			_ = conn.Close() //nolint:errcheck // 切ることだけが目的である
		}
	}
	tests := []struct {
		id, name string
		serve    http.HandlerFunc // nil なら、待ち受けていない
		cancel   bool
		want     errors.Kind
		unknown  bool
	}{
		{"e8a101", "接続できなければ、届いていない", nil, false, errors.ErrUnavailable, false},
		{"e8a102", "送った後の時間切れは、成否不明", hang, false, errors.ErrTimeout, true},
		{"e8a103", "送った後の切断は、成否不明", cut, false, errors.ErrUnavailable, true},
		{"e8a104", "送った後の中断は、成否不明", hang, true, errors.ErrCanceled, true},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			server := httptest.NewServer(tt.serve)
			t.Cleanup(server.Close)
			if tt.serve == nil {
				server.Close()
			}
			ctx, cancel := context.WithCancel(t.Context())
			t.Cleanup(cancel)
			if tt.cancel {
				time.AfterFunc(100*time.Millisecond, cancel)
			}
			traced, connected := mail.WithConnected(ctx)
			req, err := http.NewRequestWithContext(traced, http.MethodPost, server.URL, strings.NewReader("notice"))
			if err != nil {
				t.Fatal(err)
			}
			res, err := (&http.Client{Timeout: 500 * time.Millisecond}).Do(req)
			if err == nil {
				res.Body.Close()
				t.Fatal("失敗を起こせなかった")
			}

			got := mail.SendFailure(err, connected.Load())

			assert.Equal(t, tt.want, errors.KindOf(got))
			assert.Equal(t, tt.unknown, errors.Is(got, errors.ErrOutcomeUnknown))
		})
	}
}

// リダイレクトでも、Transport の再試行でも、二度目の接続だけが失敗しうる。最初の相手は要求を受け取っている。
func TestSendFailureAfterDelivery(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name string
		warm     bool // 先に一度応答させ、使い回す接続を作る
		serve    func(server *httptest.Server, w http.ResponseWriter, r *http.Request)
	}{
		{"e8a105", "リダイレクト先に接続できなくても、最初の相手には届いている", false, func(_ *httptest.Server, w http.ResponseWriter, r *http.Request) {
			closed := httptest.NewServer(nil)
			closed.Close()
			http.Redirect(w, r, closed.URL, http.StatusTemporaryRedirect)
		}},
		{"e8a106", "冪等キーがある要求の再試行で接続できなくても、最初の要求は届いている", true, func(server *httptest.Server, w http.ResponseWriter, _ *http.Request) {
			_ = server.Listener.Close() //nolint:errcheck // 次の接続を断ることだけが目的である
			if conn, _, err := http.NewResponseController(w).Hijack(); err == nil {
				_ = conn.Close() //nolint:errcheck // 切ることだけが目的である
			}
		}},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			var delivered atomic.Bool
			var server *httptest.Server
			server = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if _, err := io.Copy(io.Discard, r.Body); err != nil {
					return
				}
				if r.Method != http.MethodPost {
					return
				}
				delivered.Store(true)
				tt.serve(server, w, r)
			}))
			t.Cleanup(server.Close)
			client := &http.Client{Transport: &http.Transport{}, Timeout: 5 * time.Second}
			if tt.warm {
				res, err := client.Get(server.URL)
				if err != nil {
					t.Fatal(err)
				}
				if err := res.Body.Close(); err != nil { // 応答に本文が無いので、閉じれば接続を使い回せる
					t.Fatal(err)
				}
			}
			ctx, connected := mail.WithConnected(t.Context())
			req, err := http.NewRequestWithContext(ctx, http.MethodPost, server.URL, strings.NewReader("notice"))
			if err != nil {
				t.Fatal(err)
			}
			req.Header.Set("Idempotency-Key", "e8a1")
			res, err := client.Do(req)
			if err == nil {
				_ = res.Body.Close()
				t.Fatal("失敗を起こせなかった")
			}
			assert.True(t, delivered.Load())
			assert.ErrorContains(t, err, "dial")

			got := mail.SendFailure(err, connected.Load())

			assert.Equal(t, errors.ErrUnavailable, errors.KindOf(got))
			assert.ErrorIs(t, got, errors.ErrOutcomeUnknown)
		})
	}
}
