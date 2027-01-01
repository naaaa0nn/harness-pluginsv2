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
	"example.com/library/internal/crosscutting/integrationtest"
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

// pausingVerifier は、最初の一度だけ、認証の途中で要求を止める。
type pausingVerifier struct {
	authn.TokenVerifier
	turn   *integrationtest.Turn
	paused atomic.Bool
}

func (v *pausingVerifier) Verify(ctx context.Context, header http.Header) (authn.Subject, error) {
	if v.paused.CompareAndSwap(false, true) {
		if err := v.turn.Pause(ctx); err != nil {
			return authn.Subject{}, err
		}
	}
	return v.TokenVerifier.Verify(ctx, header)
}

type fixedClock struct{ now time.Time }

func (c fixedClock) Now() time.Time { return c.now }

func newClient(t *testing.T, db integrationtest.Database, logs io.Writer, verifier authn.TokenVerifier) (lendingv1connect.LendingServiceClient, *httptest.Server) {
	t.Helper()
	server := httptest.NewServer(app.NewMux(app.Deps{
		Pool:          db.Client(),
		ReadPool:      db.Client(),
		Logger:        slog.New(slog.NewJSONHandler(logs, nil)),
		Clock:         fixedClock{time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)},
		IDs:           idgen.NewV7(),
		TokenVerifier: verifier,
	}))
	t.Cleanup(server.Close)
	return lendingv1connect.NewLendingServiceClient(server.Client(), server.URL), server
}

func request[T any](token string, msg *T) *connect.Request[T] {
	req := connect.NewRequest(msg)
	req.Header().Set("Authorization", token)
	return req
}

func TestLendingService(t *testing.T) {
	t.Parallel()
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
		loan                   string       // 返す時に指す貸出。空なら、今の貸出を読んで指す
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
			wantItems: []string{itemB}, wantTargets: []string{itemA, itemB, itemA, itemA}, // 返す前に、今の貸出を読む
		},
		{
			id: "BDD-LENDING-010", name: "借りた本人でなくても、返せる",
			description: `Given: 蔵書Aは利用者Aに貸出中
When: 登録していない利用者Cが、自分のカードで蔵書Aを返す
Then: 蔵書Aは空きになる`,
			calls:       []call{{operation: "borrow", token: tokenA, item: itemA}, {operation: "return", token: tokenC, item: itemA}},
			wantTargets: []string{itemA, itemA, itemA},
		},
		{
			id: "77c0d6", name: "貸出中でない蔵書には、今の貸出が無い",
			description: `Given: 蔵書Aは空き
When: 蔵書Aの今の貸出を読む
Then: NotFound と not_found が返る`,
			calls:       []call{{operation: "current", token: tokenA, item: itemA, wantCode: connect.CodeNotFound, wantReason: "not_found"}},
			wantTargets: []string{itemA},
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
When: UUID でない ID で、今の貸出を読み、返す
Then: InvalidArgument と、直す項目の item_id か loan_id が返る`,
			calls: []call{
				{operation: "current", token: tokenA, item: "not-a-uuid", wantCode: connect.CodeInvalidArgument, wantReason: "item_id_malformed", wantField: "item_id"},
				{operation: "return", token: tokenA, item: "not-a-uuid", loan: itemA, wantCode: connect.CodeInvalidArgument, wantReason: "item_id_malformed", wantField: "item_id"},
				{operation: "return", token: tokenA, item: itemA, loan: "not-a-uuid", wantCode: connect.CodeInvalidArgument, wantReason: "loan_id_malformed", wantField: "loan_id"},
			},
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			ctx := t.Context()
			builders.Member(ctx, t, db, sharedvo.NewMemberIDFromUUID(uuid.MustParse(memberA)))
			for _, id := range []string{itemA, itemB} {
				builders.Item(ctx, t, db, sharedvo.NewItemIDFromUUID(uuid.MustParse(id)))
			}
			var out bytes.Buffer // server.Close で書き終えてから読む
			client, server := newClient(t, db, &out, fixedTokenVerifier{tokenA: authn.UserSubject(memberA), tokenC: authn.UserSubject(memberC)})

			for _, c := range tt.calls {
				var err error
				switch c.operation {
				case "borrow":
					_, err = client.BorrowItem(ctx, request(c.token, &lendingv1.BorrowItemRequest{ItemId: c.item}))
				case "current":
					_, err = client.GetCurrentLoan(ctx, request(c.token, &lendingv1.GetCurrentLoanRequest{ItemId: c.item}))
				case "return":
					if c.loan == "" {
						current, err := client.GetCurrentLoan(ctx, request(c.token, &lendingv1.GetCurrentLoanRequest{ItemId: c.item}))
						require.NoError(t, err)
						require.Equal(t, c.item, current.Msg.GetItemId())
						require.Equal(t, builders.Title, current.Msg.GetTitle())
						c.loan = current.Msg.GetLoanId()
					}
					_, err = client.ReturnItem(ctx, request(c.token, &lendingv1.ReturnItemRequest{ItemId: c.item, LoanId: c.loan}))
				}
				if c.wantCode == 0 {
					require.NoError(t, err)
					continue
				}
				assertRejection(t, err, c.wantCode, c.wantReason, c.wantField)
			}

			got, err := client.ListMyItems(ctx, request(tokenA, &lendingv1.ListMyItemsRequest{}))
			require.NoError(t, err)
			var items []string
			for _, item := range got.Msg.GetItems() {
				assert.Equal(t, "2026-10-15", item.GetDueOn())
				assert.Equal(t, builders.Title, item.GetTitle())
				items = append(items, item.GetItemId())
			}
			assert.Equal(t, tt.wantItems, items)
			server.Close()
			assert.Equal(t, tt.wantTargets, targets(t, &out))
		})
	}
}

func TestLendingServiceLateReturn(t *testing.T) {
	t.Parallel()
	const (
		memberA, memberB = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02", "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f12"
		itemA            = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"
		tokenA, tokenB   = "Bearer token-member-a", "Bearer token-member-b"
	)
	tests := []struct {
		id, name, description string
		wantCode              connect.Code
		wantReason            string
	}{
		{
			id: "BDD-LENDING-024", name: "遅れて届いた返却の要求は、次の人の貸出を終わらせない",
			description: `Given: 利用者Aに貸出中の蔵書Aを返す要求が、処理されずに残っている
And: 返す操作をやり直して蔵書Aが返され、利用者Bが蔵書Aを借りた
When: 残っていた要求を処理する
Then: 先に変わったと断り、蔵書Aは利用者Bに貸出中のままである`,
			wantCode: connect.CodeAborted, wantReason: "item_changed",
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			ctx, s := integrationtest.NewScenario(t)
			item := sharedvo.NewItemIDFromUUID(uuid.MustParse(itemA))
			builders.NewLentItemBuilder(sharedvo.NewMemberIDFromUUID(uuid.MustParse(memberA))).WithItem(item).Build(ctx, t, db)
			builders.Member(ctx, t, db, sharedvo.NewMemberIDFromUUID(uuid.MustParse(memberB)))
			loan := builders.CurrentLoan(ctx, t, db, item).Value().String()
			turn := integrationtest.NewTurn()
			client, _ := newClient(t, db, io.Discard, &pausingVerifier{
				TokenVerifier: fixedTokenVerifier{tokenA: authn.UserSubject(memberA), tokenB: authn.UserSubject(memberB)}, turn: turn,
			})
			giveBack := func(ctx context.Context) (*connect.Response[lendingv1.ReturnItemResponse], error) {
				return client.ReturnItem(ctx, request(tokenA, &lendingv1.ReturnItemRequest{ItemId: itemA, LoanId: loan}))
			}

			late := integrationtest.Launch(ctx, s, giveBack)
			integrationtest.Receive(t, ctx, "最初の要求が、認証で止まった", turn.Arrived)
			_, err := giveBack(ctx)
			require.NoError(t, err)
			_, err = client.BorrowItem(ctx, request(tokenB, &lendingv1.BorrowItemRequest{ItemId: itemA}))
			require.NoError(t, err)
			close(turn.Proceed)

			assertRejection(t, integrationtest.Receive(t, ctx, "最初の要求の応答", late).Err, tt.wantCode, tt.wantReason, "")
			held, err := client.ListMyItems(ctx, request(tokenB, &lendingv1.ListMyItemsRequest{}))
			require.NoError(t, err)
			require.Len(t, held.Msg.GetItems(), 1)
			require.Equal(t, itemA, held.Msg.GetItems()[0].GetItemId())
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
