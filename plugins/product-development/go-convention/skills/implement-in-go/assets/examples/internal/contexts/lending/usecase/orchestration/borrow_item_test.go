package orchestration_test

// BDD の資料: docs/lending/問題設定.md

import (
	"encoding/json/v2"
	"log/slog"
	"maps"
	"os"
	"strconv"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"pgregory.net/rapid"

	"example.com/library/internal/contexts/lending/domain/item"
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/domain/member"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/contexts/lending/testsqlcgen"
	"example.com/library/internal/contexts/lending/usecase/orchestration"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

type fixedClock struct{ now time.Time }

func (c fixedClock) Now() time.Time { return c.now }

type fixedID struct{ id uuid.UUID }

func (f fixedID) NewID() uuid.UUID { return f.id }

func TestBorrowItemUsecaseExecute(t *testing.T) {
	now := time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)
	loan1 := uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f01")
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	memberB := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f12"))
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))

	tests := []struct {
		id, name, description string
		member                sharedvo.MemberID
		lent                  int  // Given: 利用者Aが借りている冊数
		returned              bool // Given: 利用者Aは、そのうち一冊を返した
		lentToOther           bool // Given: 蔵書Aは利用者Bに貸出中
		wantErr               error
	}{
		{
			id: "b6e204", name: "10冊目を借りると、貸出が一件増える",
			description: `Given: 利用者Aは9冊借りている
And: 蔵書Aは空き
When: 利用者Aが10月1日に蔵書Aを借りる
Then: 貸した事実と貸出中の行が一件ずつ増え、返却期限は10月15日である`,
			member: memberA, lent: 9,
		},
		{
			id: "b6e205", name: "上限で断ると、何も残らない",
			description: `Given: 利用者Aは10冊借りている
And: 蔵書Aは空き
When: 利用者Aが蔵書Aを借りる
Then: 上限で断り、蔵書Aは空きのままである`,
			member: memberA, lent: 10, wantErr: member.ErrLoanLimit,
		},
		{
			id: "b6e206", name: "貸出中で断ると、何も残らない",
			description: `Given: 蔵書Aは利用者Bに貸出中
When: 利用者Aが蔵書Aを借りる
Then: 貸出中で断り、利用者Aの冊数は変わらない`,
			member: memberA, lentToOther: true, wantErr: item.ErrItemOnLoan,
		},
		{
			id: "BDD-LENDING-005", name: "上限に達した利用者が貸出中の蔵書を借りようとしたら、上限で断る",
			description: `Given: 利用者Aは10冊借りている
And: 蔵書Aは利用者Bに貸出中
When: 利用者Aが蔵書Aを借りる
Then: 上限で断る`,
			member: memberA, lent: 10, lentToOther: true, wantErr: member.ErrLoanLimit,
		},
		{
			id: "BDD-LENDING-006", name: "登録していない人は借りられない",
			description: `Given: 利用者Cは登録していない
And: 蔵書Aは空き
When: 利用者Cが蔵書Aを借りる
Then: 登録が無いので断り、蔵書Aは空きのままである`,
			member: sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f22")), wantErr: errors.ErrNotFound,
		},
		{
			id: "BDD-LENDING-009", name: "一冊返せば、続けて一冊借りられる",
			description: `Given: 利用者Aは10冊借りていて、その一冊を返した
And: 蔵書Aは空き
When: 利用者Aが蔵書Aを借りる
Then: 蔵書Aは利用者Aに貸出中になり、利用者Aは10冊借りている`,
			member: memberA, lent: 10, returned: true,
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			ctx := t.Context()
			builders.Member(ctx, t, memberA)
			builders.Item(ctx, t, itemA)
			for i := range tt.lent {
				if item := builders.NewLentItemBuilder(memberA); i == 0 && tt.returned {
					item.BuildReturned(ctx, t)
				} else {
					item.Build(ctx, t)
				}
			}
			if tt.lentToOther {
				builders.NewLentItemBuilder(memberB).WithItem(itemA).Build(ctx, t)
			}
			rows := testsqlcgen.New(suite.Reader)
			wantLoans, err := rows.ListLoansForTest(ctx)
			require.NoError(t, err)
			wantActive, err := rows.ListActiveLoansForTest(ctx)
			require.NoError(t, err)
			sut := orchestration.NewBorrowItemUsecase(
				tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler)),
				repository.NewMemberRepository(), repository.NewItemRepository(fixedClock{now}), fixedID{loan1},
			)

			err = sut.Execute(ctx, orchestration.BorrowItemInput{Member: tt.member, Item: itemA, LentAt: itemvo.NewLentAt(now)})

			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
			} else {
				require.NoError(t, err)
				loan, item, member := rdb.UUIDColumn(loan1), rdb.UUIDColumn(itemA.Value()), rdb.UUIDColumn(memberA.Value())
				wantLoans = append(wantLoans, testsqlcgen.Loan{LoanID: loan, ItemID: item, MemberID: member, LentAt: now, DueOn: time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC)})
				wantActive = append(wantActive, testsqlcgen.ActiveLoan{ItemID: item, LoanID: loan, MemberID: member})
			}
			loans, err := rows.ListLoansForTest(ctx)
			require.NoError(t, err)
			active, err := rows.ListActiveLoansForTest(ctx)
			require.NoError(t, err)
			assert.ElementsMatch(t, wantLoans, loans)
			assert.ElementsMatch(t, wantActive, active)
		})
	}

	t.Run("b6e2a0 モデルが書き出した操作列を、同じ答えで再生する", func(t *testing.T) {
		suite.Run(t)
		raw, err := os.ReadFile("testdata/traces.json")
		require.NoError(t, err)
		var traces []trace
		require.NoError(t, json.Unmarshal(raw, &traces))
		require.NotEmpty(t, traces)
		seen := map[string]int{}
		for _, trace := range traces {
			require.NotEmpty(t, trace.Steps, trace.Source)
			counter := newCounter(t, trace.Start)
			for i, want := range trace.Steps {
				got := counter.do(t, want.Op, want.Member, want.Item)
				require.Equal(t, want, got, "%s の %d 手目", trace.Source, i+1)
				seen[want.Op+" "+want.Reason]++
			}
		}
		for _, answer := range []string{"borrow ", "borrow loan_limit", "borrow item_on_loan", "return ", "return item_not_on_loan"} {
			assert.Positive(t, seen[answer], "再生しなかった答え: %q", answer)
		}
	})

	t.Run("b6e2a1 INV-01 どの順に借りて返しても、10冊を超えず、一冊を二人に貸さない", func(t *testing.T) {
		suite.Run(t)
		// 根拠: 決まり1、2、3、8。モデルの操作列より、蔵書も利用者も多く、長い列を試す。
		members := []string{"A", "B", "C"}
		items := make([]string, 14)
		for i := range items {
			items[i] = strconv.Itoa(i + 1)
		}
		var played trace // 失敗した操作列。縮小のたびに置き換わるので、最後に残るのは縮小後の列である
		t.Cleanup(func() {
			if t.Failed() {
				out, err := json.Marshal(played)
				t.Logf("モデルで再生する操作列: %s（%v）", out, err)
			}
		})
		seen := map[string]int{}
		rapid.Check(t, func(rt *rapid.T) {
			start := map[string]int{"A": rapid.IntRange(7, 10).Draw(rt, "start"), "B": 0, "C": 0}
			counter := newCounter(t, start)
			played = trace{Source: t.Name(), Start: start}
			holder := map[string]string{} // モデルの状態: 貸出中の蔵書と、借りている利用者
			count := maps.Clone(start)
			play := func(rt *rapid.T, op, member, item, reason string) {
				if reason == "" && op == "borrow" {
					holder[item] = member
					count[member]++
				}
				if reason == "" && op == "return" {
					count[holder[item]]--
					delete(holder, item)
				}
				played.Steps = append(played.Steps, step{Op: op, Member: member, Item: item}) // 途中で止まっても、その操作が残る
				got := counter.do(t, op, member, item)
				played.Steps[len(played.Steps)-1] = got
				seen[op+" "+got.Reason]++
				require.Equal(rt, step{Op: op, Member: member, Item: item, Accepted: reason == "", Reason: reason, Held: holder}, got)
				require.Equal(rt, count, counter.counts(t, members))
			}
			borrow := func(rt *rapid.T) {
				member, item := rapid.SampledFrom(members).Draw(rt, "member"), rapid.SampledFrom(items).Draw(rt, "item")
				reason := ""
				if count[member] >= 10 {
					reason = "loan_limit"
				} else if holder[item] != "" {
					reason = "item_on_loan"
				}
				play(rt, "borrow", member, item, reason)
			}
			rt.Repeat(map[string]func(*rapid.T){
				"借りる": borrow, "続けて借りる": borrow, // 返すより多く選ばせ、上限と貸出中に届かせる
				"返す": func(rt *rapid.T) {
					item, reason := rapid.SampledFrom(items).Draw(rt, "item"), ""
					if holder[item] == "" {
						reason = "item_not_on_loan"
					}
					play(rt, "return", "", item, reason)
				},
			})
		})
		for _, answer := range []string{"borrow ", "borrow loan_limit", "borrow item_on_loan", "return ", "return item_not_on_loan"} {
			assert.Positive(t, seen[answer], "一度も起きなかった答え: %q", answer)
		}
	})
}
