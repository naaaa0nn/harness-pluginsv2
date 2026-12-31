package orchestration_test

// BDD の資料: docs/lending/問題設定.md

import (
	"encoding/json/v2"
	"log/slog"
	"os"
	"strconv"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"pgregory.net/rapid"

	"example.com/library/internal/contexts/lending/domain/borrower"
	"example.com/library/internal/contexts/lending/domain/item"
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

func TestBorrowItemUsecaseExecute(t *testing.T) {
	now := time.Date(2026, 10, 8, 1, 0, 0, 0, time.UTC)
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
When: 利用者Aが10月8日に蔵書Aを借りる
Then: 貸したことが一件増え、返却期限は10月22日である`,
			member: memberA, lent: 9,
		},
		{
			id: "b6e205", name: "上限で断ると、何も残らない",
			description: `Given: 利用者Aは10冊借りている
And: 蔵書Aは空き
When: 利用者Aが蔵書Aを借りる
Then: 上限で断り、蔵書Aは空きのままである`,
			member: memberA, lent: 10, wantErr: borrower.ErrLoanLimit,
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
			member: memberA, lent: 10, lentToOther: true, wantErr: borrower.ErrLoanLimit,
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
			sut := orchestration.NewBorrowItemUsecase(
				tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler)),
				repository.NewBorrowerRepository(), repository.NewItemRepository(slog.New(slog.DiscardHandler)), fixedClock{now},
			)

			err = sut.Execute(ctx, orchestration.BorrowItemInput{Member: tt.member, Item: itemA})

			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
			} else {
				require.NoError(t, err)
				wantLoans = append(wantLoans, testsqlcgen.Loan{ItemID: rdb.UUIDColumn(itemA.Value()), LoanNo: 1, MemberID: rdb.UUIDColumn(memberA.Value()), LentAt: now, DueOn: time.Date(2026, 10, 22, 0, 0, 0, 0, time.UTC)})
			}
			loans, err := rows.ListLoansForTest(ctx)
			require.NoError(t, err)
			assert.ElementsMatch(t, wantLoans, loans)
		})
	}
}

func TestLendingSequence(t *testing.T) {
	answers := []string{
		"borrow ", "borrow overdue", "borrow penalty_period", "borrow loan_limit", "borrow item_on_loan", "return ", "return item_not_on_loan", "advance ",
	}
	tests := []struct {
		id, name, description string
		start                 map[string]int
		steps                 []step
	}{
		{
			id: "BDD-LENDING-021", name: "代わりに返しても、罰則を受けるのは借りた人である",
			description: `Given: 蔵書Aは利用者Aに貸出中で、返却期限は10月15日である
And: 10月20日に、利用者Bが蔵書Aを返した
When: 同じ日に、利用者Aと利用者Bが、別の蔵書を一冊ずつ借りる
Then: 利用者Aは罰則期間で断り、利用者Bには貸す`,
			start: map[string]int{"A": 0, "B": 0},
			steps: []step{
				{Op: "borrow", Member: "A", Item: "A", Accepted: true, Held: map[string]string{"A": "A"}},
				{Op: "advance", Days: 19, Accepted: true, Held: map[string]string{"A": "A"}},
				{Op: "return", Item: "A", Accepted: true, Held: map[string]string{}}, // 返す操作は、返す人を受け取らない
				{Op: "borrow", Member: "A", Item: "B", Reason: "penalty_period", Held: map[string]string{}},
				{Op: "borrow", Member: "B", Item: "C", Accepted: true, Held: map[string]string{"C": "B"}},
			},
		},
		{
			id: "BDD-LENDING-027", name: "続けて借りた二冊目が断られても、一冊目は取り消さない",
			description: `Given: 利用者Aは9冊借りている
And: 蔵書Aと蔵書Bは空き
When: 利用者Aが、蔵書A、蔵書Bの順に続けて借りる
Then: 蔵書Aは利用者Aに貸出中のままで、蔵書Bは上限で断る`,
			start: map[string]int{"A": 9},
			steps: []step{
				{Op: "borrow", Member: "A", Item: "A", Accepted: true, Held: map[string]string{"A": "A"}},
				{Op: "borrow", Member: "A", Item: "B", Reason: "loan_limit", Held: map[string]string{"A": "A"}},
			},
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			counter := newCounter(t, tt.start)
			for _, want := range tt.steps {
				require.Equal(t, want, counter.do(t, want))
			}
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
				require.Equal(t, want, counter.do(t, want), "%s の %d 手目", trace.Source, i+1)
				seen[want.Op+" "+want.Reason]++
			}
		}
		for _, answer := range answers {
			assert.Positive(t, seen[answer], "再生しなかった答え: %q", answer)
		}
	})

	t.Run("b6e2a1 INV-01 どの順に借りて返しても、決まりどおりに貸し、断る", func(t *testing.T) {
		suite.Run(t)
		// 根拠: 決まり1、2、3、8、9、11。モデルの操作列より、蔵書も利用者も日数も多く、長い列を試す。
		members := []string{"A", "B", "C"}
		items := make([]string, 24)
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
			start := map[string]int{"A": 0, "B": 0, "C": 0}
			counter := newCounter(t, start)
			played = trace{Source: t.Name(), Start: start}
			// モデルの状態。日は、始めた日を0として数える。
			today := 0
			holder := map[string]string{}    // 貸出中の蔵書と、借りている利用者
			due := map[string]int{}          // 貸出中の蔵書の、返却期限の日
			penaltyUntil := map[string]int{} // 罰則期間の最後の日。無ければ、罰則を受けていない
			refusal := func(member, item string) string {
				count, overdue := 0, false
				for borrowed, by := range holder {
					if by == member {
						count++
						overdue = overdue || today > due[borrowed]
					}
				}
				last, penalized := penaltyUntil[member]
				switch {
				case overdue:
					return "overdue"
				case penalized && today <= last:
					return "penalty_period"
				case count >= 10:
					return "loan_limit"
				case holder[item] != "":
					return "item_on_loan"
				}
				return ""
			}
			play := func(rt *rapid.T, want step) {
				want.Accepted, want.Held = want.Reason == "", holder
				played.Steps = append(played.Steps, want) // 途中で止まっても、その操作が残る
				got := counter.do(t, want)
				played.Steps[len(played.Steps)-1] = got
				seen[got.Op+" "+got.Reason]++
				require.Equal(rt, want, got)
			}
			borrow := func(rt *rapid.T, member, item string) {
				reason := refusal(member, item)
				if reason == "" {
					holder[item], due[item] = member, today+14
				}
				play(rt, step{Op: "borrow", Member: member, Item: item, Reason: reason})
			}
			started := 11 // 11冊目まで借りようとして、上限で断られてから始める
			if !rapid.Bool().Draw(rt, "limit") {
				started = rapid.IntRange(0, 10).Draw(rt, "start")
			}
			for i := range started {
				borrow(rt, "A", items[i])
			}
			borrowAny := func(rt *rapid.T) {
				borrow(rt, rapid.SampledFrom(members).Draw(rt, "member"), rapid.SampledFrom(items).Draw(rt, "item"))
			}
			giveBack := func(rt *rapid.T, item string) {
				reason := ""
				if member := holder[item]; member == "" {
					reason = "item_not_on_loan"
				} else {
					if today > due[item] {
						penaltyUntil[member] = today + 7
					}
					delete(holder, item)
				}
				play(rt, step{Op: "return", Item: item, Reason: reason})
			}
			rt.Repeat(map[string]func(*rapid.T){
				"借りる": borrowAny, "続けて借りる": borrowAny, // 返すより多く選ばせ、上限と貸出中に届かせる
				"返す": func(rt *rapid.T) { giveBack(rt, rapid.SampledFrom(items).Draw(rt, "item")) },
				"延滞をすべて返して、すぐ借りる": func(rt *rapid.T) { // 延滞が残ると延滞で断るので、罰則期間だけの利用者は偶然にはほとんど現れない
					member := rapid.SampledFrom(members).Draw(rt, "member")
					for _, item := range items {
						if holder[item] == member && today > due[item] {
							giveBack(rt, item)
						}
					}
					borrow(rt, member, rapid.SampledFrom(items).Draw(rt, "item"))
				},
				"日を進める": func(rt *rapid.T) {
					days := rapid.IntRange(1, 10).Draw(rt, "days")
					today += days
					play(rt, step{Op: "advance", Days: days})
				},
			})
		})
		for _, answer := range answers {
			assert.Positive(t, seen[answer], "一度も起きなかった答え: %q", answer)
		}
	})
}
