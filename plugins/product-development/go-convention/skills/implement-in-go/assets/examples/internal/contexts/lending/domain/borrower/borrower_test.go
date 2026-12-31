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
	// given は、dues の期限の蔵書を借りていて、until の日まで貸出停止の借り手である。until が0なら、停止されたことが無い。
	given := func(dues []int, until int) borrower.Borrower {
		var list []vo.Due
		for _, due := range dues {
			list = append(list, vo.NewDue(date(due)))
		}
		if until == 0 {
			return borrower.NewBorrower(memberA, list, nil)
		}
		suspendedUntil := vo.NewSuspendedUntil(date(until))
		return borrower.NewBorrower(memberA, list, &suspendedUntil)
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
		given                 borrower.Borrower
		day                   int // When: 10月の何日に借りるか
		wantErr               error
	}{
		{
			id: "BDD-LENDING-002", name: "9冊借りている利用者は、10冊目を借りられる",
			description: `Given: 利用者Aは9冊借りている
When: 利用者Aがもう一冊借りる
Then: 借りられて、10冊になる`,
			given: given(times(9, 15), 0), day: 2,
		},
		{
			id: "BDD-LENDING-003", name: "10冊借りている利用者は、11冊目を借りられない",
			description: `Given: 利用者Aは10冊借りている
When: 利用者Aがもう一冊借りる
Then: 上限で断る`,
			given: given(times(10, 15), 0), day: 2, wantErr: borrower.ErrLoanLimit,
		},
		{
			id: "a81f30", name: "上限を超えた記録がある利用者も借りられない",
			description: `Given: 上限を決める前の記録で、利用者Aは11冊借りている
When: 利用者Aがもう一冊借りる
Then: 上限で断る`,
			given: given(times(11, 15), 0), day: 2, wantErr: borrower.ErrLoanLimit,
		},
		{
			id: "BDD-LENDING-014", name: "延滞している間は借りられない",
			description: `Given: 利用者Aは、返却期限が10月15日の蔵書を返していない
When: 利用者Aが10月16日にもう一冊借りる
Then: 延滞で断る`,
			given: given([]int{15}, 0), day: 16, wantErr: borrower.ErrOverdue,
		},
		{
			id: "BDD-LENDING-015", name: "返却期限の日の当日は借りられる",
			description: `Given: 利用者Aは、返却期限が10月15日の蔵書を返していない
When: 利用者Aが10月15日にもう一冊借りる
Then: 借りられる`,
			given: given([]int{15}, 0), day: 15,
		},
		{
			id: "BDD-LENDING-018", name: "貸出停止の最後の日は借りられない",
			description: `Given: 利用者Aは、10月20日に遅れて返した
When: 利用者Aが10月27日に借りる
Then: 貸出停止で断る`,
			given: given(nil, 27), day: 27, wantErr: borrower.ErrSuspended,
		},
		{
			id: "BDD-LENDING-019", name: "貸出停止が終わった翌日は借りられる",
			description: `Given: 利用者Aは、10月20日に遅れて返した
When: 利用者Aが10月28日に借りる
Then: 借りられる`,
			given: given(nil, 27), day: 28,
		},
		{
			id: "BDD-LENDING-022", name: "延滞と貸出停止と上限が重なったら、延滞で断る",
			description: `Given: 利用者Aは10冊借りていて、返却期限はどれも10月15日である
And: 利用者Aは、10月20日に別の一冊を遅れて返した
When: 利用者Aが10月20日に借りる
Then: 延滞で断る`,
			given: given(times(10, 15), 27), day: 20, wantErr: borrower.ErrOverdue,
		},
		{
			id: "BDD-LENDING-023", name: "貸出停止と上限が重なったら、貸出停止で断る",
			description: `Given: 利用者Aは10冊借りていて、どれも延滞していない
And: 利用者Aは、10月20日に別の一冊を遅れて返した
When: 利用者Aが10月20日に借りる
Then: 貸出停止で断る`,
			given: given(times(10, 25), 27), day: 20, wantErr: borrower.ErrSuspended,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, err := tt.given.Borrow(itemA, vo.NewLentAt(october(tt.day)))
			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
				assert.Zero(t, got)
				return
			}
			require.NoError(t, err)
			assert.Equal(t, event.NewItemBorrowedEvent(itemA, memberA, vo.NewLentAt(october(tt.day))), got)
		})
	}

	t.Run("a81f31 INV-01 どんな借り手でも、延滞、貸出停止、上限の順に断る", func(t *testing.T) {
		t.Parallel()
		// 根拠: 決まり1、8、9、11。
		seen := map[string]int{}
		rapid.Check(t, func(t *rapid.T) {
			// 自由に生成すると、貸出停止だけ、上限だけで断る場合がほとんど出ない。答えを先に選び、その答えになる範囲から生成する。
			day := rapid.IntRange(16, 40).Draw(t, "day")
			days := func(from, to, atLeast, atMost int) []int {
				return rapid.SliceOfN(rapid.IntRange(from, to), atLeast, atMost).Draw(t, "dues")
			}
			answer := rapid.SampledFrom([]string{"overdue", "suspended", "limit", "lent"}).Draw(t, "answer")
			var want error
			var dues []int
			until := rapid.OneOf(rapid.Just(0), rapid.IntRange(1, day-1)) // 停止されたことが無いか、終わっている
			switch answer {
			case "overdue":
				want = borrower.ErrOverdue
				dues, until = append(days(15, 60, 0, 11), rapid.IntRange(15, day-1).Draw(t, "overdue")), rapid.IntRange(0, day+7)
			case "suspended":
				want = borrower.ErrSuspended
				dues, until = days(day, 60, 0, 12), rapid.IntRange(day, day+7)
			case "limit":
				want = borrower.ErrLoanLimit
				dues = days(day, 60, 10, 12)
			default:
				dues = days(day, 60, 0, 9)
			}

			_, err := given(dues, until.Draw(t, "until")).Borrow(itemA, vo.NewLentAt(october(day)))

			require.ErrorIs(t, err, want)
			seen[answer]++
		})
		assert.Len(t, seen, 4, "起きなかった答えがある: %v", seen)
	})
}
