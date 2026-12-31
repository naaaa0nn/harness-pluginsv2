package handler_test

import (
	"bytes"
	"context"
	"encoding/json/v2"
	"fmt"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
	"uuid"

	"connectrpc.com/connect"
	"github.com/jackc/pgx/v5/pgconn"
	"google.golang.org/protobuf/types/known/wrapperspb"

	"example.com/library/api/internal/authn"
	"example.com/library/api/internal/lending/item/domain"
	itemvo "example.com/library/api/internal/lending/item/domain/vo"
	"example.com/library/api/internal/lending/item/handler"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/log"
)

func TestOperationLogger(t *testing.T) {
	t.Parallel()
	const secret = "private-log-marker"
	const procedure = "/test.Service/Call"
	const memberA = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"
	const itemA = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"
	operationID := log.OperationID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f01"))
	verifier := fixedTokenVerifier{"Bearer " + secret: authn.UserSubject(memberA)}
	tests := []struct {
		id, name, description                                              string
		token, actorType, actorID, itemID, outcome, reason, kind, sqlState string
		accepted, succeeded, panics, unknown                               bool
		wantErr                                                            error
		code                                                               connect.Code
		level                                                              string
	}{
		{id: "e9f307", name: "認証拒否",
			description: `Given: トークンが無い
When: RPC を呼び出す
Then: 認証拒否を表すログを一行記録する`,
			actorType: "unauthenticated", outcome: "rejected",
			reason: "unauthenticated", kind: "unauthenticated", level: "INFO", code: connect.CodeUnauthenticated},
		{id: "1de382", name: "認証後の失敗",
			description: `Given: 内部 ID を確認できるトークンがある
When: RPC の実行中に外部エラーが起きる
Then: 主体と対象と結果をログに一行記録し、秘密値は含めない`,
			token: "Bearer " + secret, actorType: "user", actorID: memberA,
			itemID: itemA, outcome: "failed", reason: "conflict", kind: "conflict", sqlState: "40001", level: "INFO", code: connect.CodeAborted},
		{id: "c1b982", name: "保存値の破損",
			description: `Given: 認証済みのリクエスト
When: 破損した保存値を読む
Then: failed を ERROR で記録する`,
			token: "Bearer " + secret, actorType: "user", actorID: memberA, itemID: itemA,
			wantErr: errors.Stored(itemvo.ErrMalformedItemID, "restore_item"),
			outcome: "failed", reason: "stored_value_invalid", kind: "internal", level: "ERROR", code: connect.CodeInternal},
		{id: "e106cd", name: "コミット結果が不明",
			description: `Given: 認証済みのリクエスト
When: コミットの成否を確認できない
Then: unknown を WARN で記録し、種類は切断のまま残る`,
			token: "Bearer " + secret, actorType: "user", actorID: memberA, itemID: itemA,
			wantErr: errors.OutcomeUnknown(errors.ErrUnavailable), outcome: "unknown", unknown: true, reason: "unavailable",
			kind: "unavailable", level: "WARN", code: connect.CodeUnknown},
		{id: "383add", name: "業務の拒否",
			description: `Given: 認証済みのリクエスト
When: 蔵書が貸出中である
Then: rejected を INFO で記録する`,
			token: "Bearer " + secret, actorType: "user", actorID: memberA, itemID: itemA,
			wantErr: domain.ErrItemOnLoan, outcome: "rejected", reason: "item_on_loan",
			kind: "precondition", level: "INFO", code: connect.CodeFailedPrecondition},
		{id: "46acb9", name: "成功",
			description: `Given: 認証済みのリクエスト
When: RPC に成功する
Then: 主体と対象を INFO で一行記録する`,
			token: "Bearer " + secret, succeeded: true},
		{id: "a70d3e", name: "panic",
			description: `Given: 認証済みのリクエスト
When: RPC の実行中に panic が起きる
Then: 内部エラーを返し、起きた場所を ERROR で一行記録し、panic の値は含めない`,
			token: "Bearer " + secret, actorType: "user", actorID: memberA, itemID: itemA, panics: true,
			outcome: "failed", reason: "internal", kind: "internal", level: "ERROR", code: connect.CodeInternal},
		{id: "91c64e", name: "非同期処理の受付",
			description: `Given: ワーカーが処理する操作
When: 受付が確定する
Then: 受付を、処理 ID を付けて一行記録する`,
			token: "Bearer " + secret, accepted: true},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			var out bytes.Buffer
			logger := slog.New(slog.NewJSONHandler(&out, nil))
			now := func() time.Time { return time.Unix(0, 0) }
			interceptor := handler.OperationLogger(logger, now, func() string { return "req-7" })
			handler := connect.NewUnaryHandler(procedure,
				func(ctx context.Context, req *connect.Request[wrapperspb.StringValue]) (*connect.Response[wrapperspb.StringValue], error) {
					if req.Msg.GetValue() != itemA {
						return nil, errors.ErrInvalidInput
					}
					op := log.OperationFromContext(ctx)
					op.Target = slog.String("item_id", req.Msg.GetValue())
					if tt.panics {
						panic(secret)
					}
					if tt.succeeded || tt.accepted {
						if tt.accepted {
							op.Outcome, op.OperationID = "accepted", operationID
						}
						return connect.NewResponse(wrapperspb.String("ok")), nil
					}
					if tt.wantErr != nil {
						return nil, tt.wantErr
					}
					cause := &pgconn.PgError{Code: "40001", Message: secret, Detail: secret, Hint: secret}
					return nil, fmt.Errorf("%w: %w", errors.ErrConflict, cause)
				},
				connect.WithInterceptors(interceptor, handler.Authenticate(verifier.Verify)),
			)
			req := httptest.NewRequestWithContext(t.Context(), http.MethodPost, procedure, strings.NewReader(`"`+itemA+`"`))
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("Connect-Protocol-Version", "1")
			req.Header.Set("Authorization", tt.token)
			rec := httptest.NewRecorder()
			handler.ServeHTTP(rec, req)

			if tt.succeeded || tt.accepted {
				var entry map[string]any
				if err := json.Unmarshal(out.Bytes(), &entry); err != nil { // 二行あれば、ここで失敗する
					t.Fatal(err)
				}
				want := map[string]any{"outcome": "success", "operation_id": nil}
				if tt.accepted {
					want = map[string]any{"outcome": "accepted", "operation_id": operationID.String()}
				}
				if entry["operation_id"] != want["operation_id"] || entry["outcome"] != want["outcome"] || entry["actor_id"] != memberA || entry["item_id"] != itemA {
					t.Fatalf("結果、処理 ID、主体、対象のどれかが期待と異なる: %v", entry)
				}
				return
			}
			if strings.Contains(out.String(), secret) || bytes.Count(out.Bytes(), []byte("\n")) != 1 {
				t.Fatal("ログが一行でないか、秘密が含まれている")
			}
			var entry map[string]any
			if err := json.Unmarshal(out.Bytes(), &entry); err != nil {
				t.Fatal(err)
			}
			want := map[string]string{
				"actor_type": tt.actorType, "operation": procedure, "outcome": tt.outcome, "level": tt.level,
				"request_id": "req-7", "code": tt.code.String(), "actor_id": tt.actorID,
				"item_id": tt.itemID, "reason": tt.reason, "kind": tt.kind, "sqlstate": tt.sqlState,
			}
			if entry["duration_ms"] != float64(0) || entry["outcome_unknown"] != tt.unknown {
				t.Error("経過ミリ秒か成否不明が期待と異なる")
			}
			if location, ok := entry["panic_function"].(string); ok != tt.panics || tt.panics && !strings.Contains(location, "TestOperationLogger") {
				t.Errorf("panic の場所が期待と異なる: %v", entry["panic_function"])
			}
			for key, value := range want {
				got, present := entry[key]
				if value == "" && present || value != "" && got != value {
					t.Errorf("%s の記録が期待と異なる", key)
				}
			}
		})
	}
}
