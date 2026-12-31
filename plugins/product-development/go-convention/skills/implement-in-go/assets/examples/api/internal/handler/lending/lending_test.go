package lending_test

// BDD の資料: docs/lending/問題設定.md

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json/v2"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"sync/atomic"
	"testing"
	"time"
	"uuid"

	"connectrpc.com/connect"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/api/internal/app"
	"example.com/library/api/internal/authn"
	commonv1 "example.com/library/gen/common/v1"
	lendingv1 "example.com/library/gen/lending/v1"
	"example.com/library/gen/lending/v1/lendingv1connect"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/idgen"
	sharedvo "example.com/library/internal/shared/vo"
)

// fixedTokenVerifier は、トークンから主体への対応である。
type fixedTokenVerifier map[string]authn.Subject

func (v fixedTokenVerifier) Verify(_ context.Context, header http.Header) (authn.Subject, error) {
	if subject, ok := v[header.Get("Authorization")]; ok {
		return subject, nil
	}
	return authn.Subject{}, errors.ErrUnauthenticated
}

// tickingClock は、読むたびに一秒進む時計である。貸した時刻と同じ時刻には返せないので、進める。
type tickingClock struct {
	start time.Time
	reads atomic.Int64
}

func (c *tickingClock) Now() time.Time {
	return c.start.Add(time.Duration(c.reads.Add(1)) * time.Second)
}

func TestLendingService(t *testing.T) {
	const (
		memberA = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"
		itemA   = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"
		itemB   = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f04"
		tokenA  = "Bearer token-member-a"
		memberC = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f22" // 登録していない
		tokenC  = "Bearer token-member-c"
	)
	type call struct {
		operation, token, item string
		wantCode               connect.Code // 0 なら成功
		wantReason, wantField  string
	}
	tests := []struct {
		id, name, description string
		calls                 []call
		wantItems             []string // 最後に、利用者Aが借りている蔵書
		wantTargets           []string // 操作のログに残る、対象の蔵書
	}{
		{
			id: "3e91aa", name: "借りて返すと、一覧から消える",
			description: `Given: 蔵書Aと蔵書Bは空き
When: 利用者Aが蔵書Aと蔵書Bを借り、蔵書Aを返す
Then: 借りているのは蔵書Bだけで、返却期限は10月15日である`,
			calls:     []call{{operation: "borrow", token: tokenA, item: itemA}, {operation: "borrow", token: tokenA, item: itemB}, {operation: "return", token: tokenA, item: itemA}},
			wantItems: []string{itemB}, wantTargets: []string{itemA, itemB, itemA},
		},
		{
			id: "BDD-LENDING-010", name: "借りた本人でなくても、返せる",
			description: `Given: 蔵書Aは利用者Aに貸出中
When: 登録していない利用者Cが、自分のカードで蔵書Aを返す
Then: 蔵書Aは空きになる`,
			calls:       []call{{operation: "borrow", token: tokenA, item: itemA}, {operation: "return", token: tokenC, item: itemA}},
			wantTargets: []string{itemA, itemA},
		},
		{
			id: "77c0d5", name: "登録していない人が借りようとしたら、存在しないと返す",
			description: `Given: 利用者Cは登録していない
When: 利用者Cが、自分のカードで蔵書Aを借りる
Then: NotFound と not_found が返る`,
			calls:       []call{{operation: "borrow", token: tokenC, item: itemA, wantCode: connect.CodeNotFound, wantReason: "not_found"}},
			wantTargets: []string{itemA},
		},
		{
			id: "77c0d4", name: "業務の拒否は、理由コードで返る",
			description: `Given: 蔵書Aは利用者Aに貸出中
When: もう一度、蔵書Aを借りる
Then: FailedPrecondition と item_on_loan が返る`,
			calls: []call{
				{operation: "borrow", token: tokenA, item: itemA},
				{operation: "borrow", token: tokenA, item: itemA, wantCode: connect.CodeFailedPrecondition, wantReason: "item_on_loan"},
			},
			wantItems: []string{itemA}, wantTargets: []string{itemA, itemA},
		},
		{
			id: "9b25e1", name: "トークンが無い要求は断る",
			description: `Given: 認証情報が無い
When: 蔵書Aを借りる
Then: Unauthenticated が返り、蔵書Aは貸出中にならない`,
			calls: []call{{operation: "borrow", item: itemA, wantCode: connect.CodeUnauthenticated, wantReason: "unauthenticated"}},
		},
		{
			id: "d18f36", name: "ID の形式が不正なら、直す項目を返す",
			description: `Given: 利用者Aのトークンがある
When: UUID でない ID で返す
Then: InvalidArgument と、直す項目 item_id が返る`,
			calls: []call{{operation: "return", token: tokenA, item: "not-a-uuid", wantCode: connect.CodeInvalidArgument, wantReason: "item_id_malformed", wantField: "item_id"}},
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			ctx := t.Context()
			builders.Member(ctx, t, sharedvo.NewMemberIDFromUUID(uuid.MustParse(memberA)))
			for _, id := range []string{itemA, itemB} {
				builders.Item(ctx, t, sharedvo.NewItemIDFromUUID(uuid.MustParse(id)))
			}
			var out bytes.Buffer // server.Close で書き終えてから読む
			server := httptest.NewServer(app.NewMux(app.Deps{
				Pool:          suite.Database.Client(),
				ReadPool:      suite.Database.Client(),
				Logger:        slog.New(slog.NewJSONHandler(&out, nil)),
				Clock:         &tickingClock{start: time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)},
				IDs:           idgen.NewV7(),
				TokenVerifier: fixedTokenVerifier{tokenA: authn.UserSubject(memberA), tokenC: authn.UserSubject(memberC)},
			}))
			t.Cleanup(server.Close)
			client := lendingv1connect.NewLendingServiceClient(server.Client(), server.URL)

			for _, c := range tt.calls {
				var err error
				if c.operation == "borrow" {
					req := connect.NewRequest(&lendingv1.BorrowItemRequest{ItemId: c.item})
					req.Header().Set("Authorization", c.token)
					_, err = client.BorrowItem(ctx, req)
				} else {
					req := connect.NewRequest(&lendingv1.ReturnItemRequest{ItemId: c.item})
					req.Header().Set("Authorization", c.token)
					_, err = client.ReturnItem(ctx, req)
				}
				if c.wantCode == 0 {
					require.NoError(t, err)
					continue
				}
				assertRejection(t, err, c.wantCode, c.wantReason, c.wantField)
			}

			req := connect.NewRequest(&lendingv1.ListMyItemsRequest{})
			req.Header().Set("Authorization", tokenA)
			got, err := client.ListMyItems(ctx, req)
			require.NoError(t, err)
			var items []string
			for _, item := range got.Msg.GetItems() {
				assert.Equal(t, "2026-10-15", item.GetDueOn())
				items = append(items, item.GetItemId())
			}
			assert.Equal(t, tt.wantItems, items)
			server.Close()
			assert.Equal(t, tt.wantTargets, targets(t, &out))
		})
	}
}

// targets は、操作のログに残った対象を、残った順に返す。
func targets(t *testing.T, logs io.Reader) []string {
	t.Helper()
	var items []string
	for lines := bufio.NewScanner(logs); lines.Scan(); {
		var line struct {
			ItemID string `json:"item_id"`
		}
		require.NoError(t, json.Unmarshal(lines.Bytes(), &line))
		if line.ItemID != "" {
			items = append(items, line.ItemID)
		}
	}
	return items
}

func assertRejection(t *testing.T, err error, code connect.Code, reason, field string) {
	t.Helper()
	refused, ok := errors.AsType[*connect.Error](err)
	require.True(t, ok, "%v", err)
	require.Equal(t, code, refused.Code())
	require.Len(t, refused.Details(), 1)
	detail, err := refused.Details()[0].Value()
	require.NoError(t, err)
	rejection, ok := detail.(*commonv1.Rejection)
	require.True(t, ok)
	assert.Equal(t, reason, rejection.GetReason())
	assert.Equal(t, field, rejection.GetField())
}
