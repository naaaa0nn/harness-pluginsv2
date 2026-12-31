package borrower_test

// BDD の資料: docs/lending/問題設定.md

import (
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"pgregory.net/rapid"

	"example.com/library/internal/contexts/lending/domain/borrower"
	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// october は、2026年10月 day 日の、日本時間の正午である。
func october(day int) time.Time { return time.Date(2026, 10, day, 3, 0, 0, 0, time.UTC) }

func TestBorrowerBorrow(t *testing.T) {
	t.Parallel()
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	date := func(day int) time.Time { return time.Date(2026, 10, day, 0, 0, 0, 0, time.UTC) }
	lent := func(due int) event.Lent {
		return event.NewLent(sharedvo.NewItemIDFromUUID(uuid.New()), vo.FirstLoanNumber(), memberA, vo.NewLentAt(october(due-14)), vo.NewDue(date(due)))
	}
	// history は、dues の期限の蔵書を借りたままで、lateDays の日に一冊ずつ遅れて返した借り手の履歴である。
	history := func(dues []int, lateDays ...int) event.History {
		var lents []event.Lent
		var returns []event.Returned
		for _, due := range dues {
			lents = append(lents, lent(due))
		}
		for _, day := range lateDays {
			evt := lent(day - 1)
			lents = append(lents, evt)
			returns = append(returns, event.NewLateReturned(evt.Item(), evt.Number(), vo.NewReturnedAt(october(day)), vo.NewPenalty(date(day+7))))
		}
		return event.NewHistory(lents, returns)
	}
	times := func(n, due int) []int {
		dues := make([]int, n)
		for i := range dues {
			dues[i] = due
		}
		return dues
	}
	tests := []struct {
		id, name, description string
		history               event.History
		day                   int // When: 10月の何日に借りるか
		wantErr               error
	}{
		{
			id: "BDD-LENDING-002", name: "9冊借りている利用者は、10冊目を借りられる",
			description: `Given: 利用者Aは9冊借りている
When: 利用者Aがもう一冊借りる
Then: 借りられて、10冊になる`,
			history: history(times(9, 15)), day: 2,
		},
		{
			id: "BDD-LENDING-003", name: "10冊借りている利用者は、11冊目を借りられない",
			description: `Given: 利用者Aは10冊借りている
When: 利用者Aがもう一冊借りる
Then: 上限で断る`,
			history: history(times(10, 15)), day: 2, wantErr: borrower.ErrLoanLimit,
		},
		{
			id: "a81f30", name: "上限を超えた記録がある利用者も借りられない",
			description: `Given: 上限を決める前の記録で、利用者Aは11冊借りている
When: 利用者Aがもう一冊借りる
Then: 上限で断る`,
			history: history(times(11, 15)), day: 2, wantErr: borrower.ErrLoanLimit,
		},
		{
			id: "BDD-LENDING-014", name: "延滞している間は借りられない",
			description: `Given: 利用者Aは、返却期限が10月15日の蔵書を返していない
When: 利用者Aが10月16日にもう一冊借りる
Then: 延滞で断る`,
			history: history([]int{15}), day: 16, wantErr: borrower.ErrOverdue,
		},
		{
			id: "BDD-LENDING-015", name: "返却期限の日の当日は借りられる",
			description: `Given: 利用者Aは、返却期限が10月15日の蔵書を返していない
When: 利用者Aが10月15日にもう一冊借りる
Then: 借りられる`,
			history: history([]int{15}), day: 15,
		},
		{
			id: "BDD-LENDING-018", name: "罰則期間の最後の日は借りられない",
			description: `Given: 利用者Aは、10月20日に遅れて返した
When: 利用者Aが10月27日に借りる
Then: 罰則期間で断る`,
			history: history(nil, 20), day: 27, wantErr: borrower.ErrPenaltyPeriod,
		},
		{
			id: "BDD-LENDING-019", name: "罰則期間が終わった翌日は借りられる",
			description: `Given: 利用者Aは、10月20日に遅れて返した
When: 利用者Aが10月28日に借りる
Then: 借りられる`,
			history: history(nil, 20), day: 28,
		},
		{
			id: "BDD-LENDING-020", name: "遅れた返却が二つあれば、遅いほうの罰則期間が終わるまで借りられない",
			description: `Given: 利用者Aは、10月20日と10月22日に、一冊ずつ遅れて返した
When: 利用者Aが10月29日に借りる
Then: 罰則期間で断る`,
			history: history(nil, 22, 20), day: 29, wantErr: borrower.ErrPenaltyPeriod,
		},
		{
			id: "BDD-LENDING-022", name: "延滞と罰則期間と上限が重なったら、延滞で断る",
			description: `Given: 利用者Aは10冊借りていて、返却期限はどれも10月15日である
And: 利用者Aは、10月20日に別の一冊を遅れて返した
When: 利用者Aが10月20日に借りる
Then: 延滞で断る`,
			history: history(times(10, 15), 20), day: 20, wantErr: borrower.ErrOverdue,
		},
		{
			id: "BDD-LENDING-023", name: "罰則期間と上限が重なったら、罰則期間で断る",
			description: `Given: 利用者Aは10冊借りていて、どれも延滞していない
And: 利用者Aは、10月20日に別の一冊を遅れて返した
When: 利用者Aが10月20日に借りる
Then: 罰則期間で断る`,
			history: history(times(10, 25), 20), day: 20, wantErr: borrower.ErrPenaltyPeriod,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, err := borrower.Restore(memberA, tt.history).Borrow(itemA, vo.NewLentAt(october(tt.day)))
			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
				assert.Zero(t, got)
				return
			}
			require.NoError(t, err)
			assert.Equal(t, event.NewBorrowed(memberA, itemA, vo.NewLentAt(october(tt.day))), got)
		})
	}

	t.Run("a81f31 INV-01 どんな履歴でも、先に変わった、延滞、罰則期間、上限の順に断る", func(t *testing.T) {
		t.Parallel()
		// 根拠: 決まり1、8、9、11、12。
		seen := map[error]int{}
		rapid.Check(t, func(t *rapid.T) {
			// 自由に生成すると、罰則期間だけ、上限だけで断る場合がほとんど出ない。答えを先に選び、その答えになる範囲から生成する。
			day := rapid.IntRange(16, 40).Draw(t, "day")
			days := func(from, to, atLeast, atMost int, label string) []int {
				return rapid.SliceOfN(rapid.IntRange(from, to), atLeast, atMost).Draw(t, label)
			}
			var dues, lateDays []int
			switch rapid.SampledFrom([]string{"先に変わった", "延滞", "罰則期間", "上限", "借りられる"}).Draw(t, "case") {
			case "先に変わった":
				dues = days(15, 60, 0, 12, "dues")
				lateDays = append(days(1, 40, 0, 1, "lateDays"), days(day+1, day+10, 1, 1, "after")...)
			case "延滞":
				dues = append(days(15, 60, 0, 11, "dues"), days(15, day-1, 1, 1, "overdue")...)
				lateDays = days(1, day, 0, 2, "lateDays")
			case "罰則期間":
				dues = days(day, 60, 0, 12, "dues")
				lateDays = append(days(1, day, 0, 1, "lateDays"), days(day-7, day, 1, 1, "penalized")...)
			case "上限":
				dues, lateDays = days(day, 60, 10, 12, "dues"), days(1, day-8, 0, 2, "lateDays")
			case "借りられる":
				dues, lateDays = days(day, 60, 0, 9, "dues"), days(1, day-8, 0, 2, "lateDays")
			}
			var want error
			if len(dues) >= 10 {
				want = borrower.ErrLoanLimit
			}
			for _, late := range lateDays {
				if day <= late+7 {
					want = borrower.ErrPenaltyPeriod
				}
			}
			for _, due := range dues {
				if day > due {
					want = borrower.ErrOverdue
				}
			}
			for _, late := range lateDays {
				if late > day {
					want = borrower.ErrBorrowerChanged
				}
			}

			_, err := borrower.Restore(memberA, history(dues, lateDays...)).Borrow(itemA, vo.NewLentAt(october(day)))

			require.ErrorIs(t, err, want)
			seen[want]++
		})
		for _, want := range []error{nil, borrower.ErrBorrowerChanged, borrower.ErrOverdue, borrower.ErrPenaltyPeriod, borrower.ErrLoanLimit} {
			assert.Positive(t, seen[want], "%v", want)
		}
	})
}

func TestBorrowerBorrowAfterChange(t *testing.T) {
	t.Parallel()
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	ten := october(8) // 借りる操作を始めた時刻
	lent := func(at time.Time) event.Lent {
		return event.NewLent(sharedvo.NewItemIDFromUUID(uuid.New()), vo.FirstLoanNumber(), memberA, vo.NewLentAt(at), vo.NewLentAt(at).Due())
	}
	// history は、lentAt に count 冊借り、そのうち一冊を returnedAt に返した借り手の履歴である。
	history := func(count int, lentAt, returnedAt time.Time) event.History {
		var lents []event.Lent
		for range count {
			lents = append(lents, lent(lentAt))
		}
		return event.NewHistory(lents, []event.Returned{event.NewReturned(lents[0].Item(), lents[0].Number(), vo.NewReturnedAt(returnedAt))})
	}
	tests := []struct {
		id, name, description string
		history               event.History
		item                  sharedvo.ItemID
		at                    vo.LentAt
		wantErr               error
	}{
		{
			id: "BDD-LENDING-028", name: "操作を始めた後の返却で空いた枠では、借りられない",
			description: `Given: 利用者Aは10冊借りている
And: 利用者Aが10時に借りる操作を始め、その処理が進む前に、別の貸出機で利用者Aの一冊が10時1分に返された
When: 10時に始めた操作を処理する
Then: 先に変わったと断る`,
			history: history(10, october(1), ten.Add(time.Minute)), item: itemA, at: vo.NewLentAt(ten), wantErr: borrower.ErrBorrowerChanged,
		},
		{
			id: "a81f32", name: "操作を始めたのと同じ時刻の返却なら、空いた枠で借りられる",
			description: `Given: 利用者Aは10冊借りていて、その一冊を10時に返した
When: 同じ10時に始めた、借りる操作を処理する
Then: 借りられる`,
			history: history(10, october(1), ten), item: itemA, at: vo.NewLentAt(ten),
		},
		{
			id: "a81f33", name: "後の返却があれば、延滞していても、先に変わったと断る",
			description: `Given: 利用者Aは2冊を延滞している
And: 利用者Aが10時に借りる操作を始めた後、そのうち一冊が10時1分に返された
When: 10時に始めた操作を処理する
Then: 先に変わったと断る`,
			history: history(2, ten.AddDate(0, 0, -20), ten.Add(time.Minute)), item: itemA, at: vo.NewLentAt(ten), wantErr: borrower.ErrBorrowerChanged,
		},
		{
			id: "a81f34", name: "別の蔵書を後の時刻に借りていても、借りられる",
			description: `Given: 利用者Aは、別の蔵書を10時1分に借りた
When: 10時に始めた、借りる操作を処理する
Then: 借りられる`,
			history: event.NewHistory([]event.Lent{lent(ten.Add(time.Minute))}, nil), item: itemA, at: vo.NewLentAt(ten),
		},
		{
			id: "a81f35", name: "蔵書が無ければ借りない",
			description: `Given: 利用者Aは何も借りていない
When: 蔵書を渡さずに借りる
Then: 内部の誤りとして断る`,
			at: vo.NewLentAt(ten), wantErr: borrower.ErrMissingInput,
		},
		{
			id: "a81f36", name: "借りる時刻が無ければ借りない",
			description: `Given: 利用者Aは何も借りていない
When: 時刻を渡さずに借りる
Then: 内部の誤りとして断る`,
			item: itemA, wantErr: borrower.ErrMissingInput,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, err := borrower.Restore(memberA, tt.history).Borrow(tt.item, tt.at)
			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
				assert.Zero(t, got)
				return
			}
			require.NoError(t, err)
			assert.Equal(t, event.NewBorrowed(memberA, tt.item, tt.at), got)
		})
	}
}
