package item_test

// BDD の資料: docs/lending/問題設定.md

import (
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// jst は、日本時間の2026年10月の時刻である。
func jst(day, hour, minute int) time.Time {
	return time.Date(2026, 10, day, hour-9, minute, 0, 0, time.UTC)
}

func date(day int) time.Time { return time.Date(2026, 10, day, 0, 0, 0, 0, time.UTC) }

func TestItem(t *testing.T) {
	t.Parallel()
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	itemB := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f13"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	loan := vo.NewLoanIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f31"))
	earlier := vo.NewLoanIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f30"))
	lend := func(borrowed sharedvo.ItemID, at time.Time) func(item.Item) (any, error) {
		return func(i item.Item) (any, error) {
			return i.Lend(event.NewItemBorrowedEvent(borrowed, memberA, vo.NewLentAt(at)))
		}
	}
	giveBack := func(loan vo.LoanID, at time.Time) func(item.Item) (any, error) {
		return func(i item.Item) (any, error) { return i.Return(loan, vo.NewReturnedAt(at)) }
	}
	available := item.NewAvailable(itemA)
	onLoan := item.NewOnLoan(itemA, loan, memberA, vo.NewDue(date(15)))

	tests := []struct {
		id, name, description string
		given                 item.Item
		when                  func(item.Item) (any, error)
		want                  any
		wantErr               error
	}{
		{
			id: "BDD-LENDING-001", name: "空きの蔵書を借りると、14日後が返却期限になる",
			description: `Given: 蔵書Aは空き
When: 利用者Aが10月1日に蔵書Aを借りる
Then: 蔵書Aは利用者Aに貸出中になり、返却期限は10月15日である`,
			given: available, when: lend(itemA, jst(1, 10, 0)),
			want: event.NewItemLentEvent(itemA, memberA, vo.NewLentAt(jst(1, 10, 0)), vo.NewDue(date(15))),
		},
		{
			id: "BDD-LENDING-004", name: "貸出中の蔵書は借りられない",
			description: `Given: 蔵書Aは利用者Bに貸出中
When: 利用者Aが蔵書Aを借りる
Then: 貸出中で断る`,
			given: onLoan, when: lend(itemA, jst(2, 10, 0)), wantErr: item.ErrItemOnLoan,
		},
		{
			id: "BDD-LENDING-007", name: "貸出中の蔵書を返すと、空きになる",
			description: `Given: 蔵書Aは貸出中
When: 蔵書Aを返す
Then: 蔵書Aは空きになる`,
			given: onLoan, when: giveBack(loan, jst(8, 10, 0)),
			want: event.NewItemReturnedEvent(itemA, loan, vo.NewReturnedAt(jst(8, 10, 0))),
		},
		{
			id: "BDD-LENDING-008", name: "空きの蔵書は返せない",
			description: `Given: 蔵書Aは空き
When: 蔵書Aを返す
Then: 貸出中でないので断る`,
			given: available, when: giveBack(loan, jst(8, 10, 0)), wantErr: item.ErrItemNotOnLoan,
		},
		{
			id: "BDD-LENDING-016", name: "遅れて返すと、返した日の7日後まで貸出停止になる",
			description: `Given: 蔵書Aは利用者Aに貸出中で、返却期限は10月15日である
When: 10月20日に蔵書Aを返す
Then: 蔵書Aは空きになり、利用者Aは10月27日まで貸出停止になる`,
			given: onLoan, when: giveBack(loan, jst(20, 10, 0)),
			want: event.NewLateItemReturnedEvent(itemA, loan, vo.NewReturnedAt(jst(20, 10, 0)),
				event.NewMemberSuspendedEvent(memberA, vo.NewReturnedAt(jst(20, 10, 0)), vo.NewSuspendedUntil(date(27)))),
		},
		{
			id: "BDD-LENDING-017", name: "返却期限の日の当日に返せば、貸出停止にならない",
			description: `Given: 蔵書Aは利用者Aに貸出中で、返却期限は10月15日である
When: 10月15日に蔵書Aを返す
Then: 蔵書Aは空きになり、利用者Aは貸出停止にならない`,
			given: onLoan, when: giveBack(loan, jst(15, 23, 59)),
			want: event.NewItemReturnedEvent(itemA, loan, vo.NewReturnedAt(jst(15, 23, 59))),
		},
		{
			id: "20c7e8", name: "終わった貸出を指して、今の貸出を終わらせることはできない",
			description: `Given: 蔵書Aは返された後、もう一度貸されている
When: 前の貸出を指して蔵書Aを返す
Then: 先に変わったと断る`,
			given: onLoan, when: giveBack(earlier, jst(8, 10, 0)), wantErr: item.ErrItemChanged,
		},
		{
			id: "20c7ea", name: "借り手が別の蔵書を借りたのなら、空きでも貸さない",
			description: `Given: 蔵書Aは空き
When: 借り手が蔵書Bを借りたことで、蔵書Aを貸そうとする
Then: 内部の誤りとして断る`,
			given: available, when: lend(itemB, jst(1, 10, 0)), wantErr: item.ErrOtherItem,
		},
		{
			id: "20c7eb", name: "借り手が別の蔵書を借りたのなら、貸出中とは答えない",
			description: `Given: 蔵書Aは貸出中
When: 借り手が蔵書Bを借りたことで、蔵書Aを貸そうとする
Then: 内部の誤りとして断る`,
			given: onLoan, when: lend(itemB, jst(2, 10, 0)), wantErr: item.ErrOtherItem,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, err := tt.when(tt.given)
			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
				assert.Zero(t, got)
				return
			}
			require.NoError(t, err)
			assert.Equal(t, tt.want, got)
		})
	}
}
