package mail_test

import (
	"context"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"

	"example.com/library/api/internal/external/mail"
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
			req, err := http.NewRequestWithContext(ctx, http.MethodPost, server.URL, strings.NewReader("notice"))
			if err != nil {
				t.Fatal(err)
			}
			res, err := (&http.Client{Timeout: 500 * time.Millisecond}).Do(req)
			if err == nil {
				res.Body.Close()
				t.Fatal("失敗を起こせなかった")
			}

			got := mail.SendFailure(err)

			assert.Equal(t, tt.want, errors.KindOf(got))
			assert.Equal(t, tt.unknown, errors.Is(got, errors.ErrOutcomeUnknown))
		})
	}
}
