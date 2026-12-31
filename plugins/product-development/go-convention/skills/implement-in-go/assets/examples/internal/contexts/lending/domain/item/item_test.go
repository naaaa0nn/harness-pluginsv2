package item_test

// BDD の資料: docs/lending/問題設定.md

import (
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"pgregory.net/rapid"

	"example.com/library/internal/contexts/lending/domain/item"
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

func TestItem(t *testing.T) {
	t.Parallel()
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	loan1 := sharedvo.NewLoanIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f01"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	available, err := item.RestoreAvailable(itemA)
	require.NoError(t, err)
	onLoan, err := item.RestoreOnLoan(itemA, loan1)
	require.NoError(t, err)
	morning := itemvo.NewLentAt(time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)) // 日本時間の10月1日 10:00
	lend := func(loan sharedvo.LoanID, permit vo.BorrowPermit, at itemvo.LentAt) func(item.Item) (item.Item, any, error) {
		return func(i item.Item) (item.Item, any, error) {
			res, err := i.Lend(loan, permit, at)
			return res.Next, [4]any{res.Event.Item(), res.Event.Loan(), res.Event.Member(), res.Event.Due().Value().Format(time.DateOnly)}, err
		}
	}
	giveBack := func(i item.Item) (item.Item, any, error) {
		res, err := i.Return()
		return res.Next, [2]any{res.Event.Item(), res.Event.Loan()}, err
	}

	tests := []struct {
		id, name, description string
		item                  item.Item // Given
		when                  func(item.Item) (item.Item, any, error)
		wantNext              item.Item
		wantEvent             any
		wantErr               error
	}{
		{
			id: "BDD-LENDING-001", name: "空きの蔵書を借りると、14日後が返却期限になる",
			description: `Given: 蔵書Aは空き
When: 利用者Aが10月1日に蔵書Aを借りる
Then: 蔵書Aは利用者Aに貸出中になり、返却期限は10月15日である`,
			item: available, when: lend(loan1, vo.NewBorrowPermit(memberA), morning),
			wantNext: onLoan, wantEvent: [4]any{itemA, loan1, memberA, "2026-10-15"},
		},
		{
			id: "BDD-LENDING-004", name: "貸出中の蔵書は借りられない",
			description: `Given: 蔵書Aは利用者Bに貸出中
When: 利用者Aが蔵書Aを借りる
Then: 貸出中で断る`,
			item: onLoan, when: lend(loan1, vo.NewBorrowPermit(memberA), morning), wantErr: item.ErrItemOnLoan,
		},
		{
			id: "BDD-LENDING-007", name: "貸出中の蔵書を返すと、空きになる",
			description: `Given: 蔵書Aは貸出中
When: 蔵書Aを返す
Then: 蔵書Aは空きになる`,
			item: onLoan, when: giveBack, wantNext: available, wantEvent: [2]any{itemA, loan1},
		},
		{
			id: "BDD-LENDING-008", name: "空きの蔵書は返せない",
			description: `Given: 蔵書Aは空き
When: 蔵書Aを返す
Then: 貸出中でないので断る`,
			item: available, when: giveBack, wantErr: item.ErrItemNotOnLoan,
		},
		{
			id: "20c7e2", name: "貸出の ID を渡し忘れたら貸さない",
			description: `Given: 蔵書Aは空き
When: 貸出の ID を渡さずに借りる
Then: 内部の誤りとして断る`,
			item: available, when: lend(sharedvo.LoanID{}, vo.NewBorrowPermit(memberA), morning), wantErr: item.ErrMissingID,
		},
		{
			id: "20c7e3", name: "貸出の許可が無ければ貸さない",
			description: `Given: 蔵書Aは空き
When: 貸出の許可を渡さずに借りる
Then: 内部の誤りとして断る`,
			item: available, when: lend(loan1, vo.BorrowPermit{}, morning), wantErr: item.ErrMissingPermit,
		},
		{
			id: "20c7e6", name: "貸した時刻が無ければ貸さない",
			description: `Given: 蔵書Aは空き
When: 貸した時刻を渡さずに借りる
Then: 内部の誤りとして断る`,
			item: available, when: lend(loan1, vo.NewBorrowPermit(memberA), itemvo.LentAt{}), wantErr: item.ErrMissingLentAt,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			next, event, err := tt.when(tt.item)
			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
				assert.Nil(t, next)
				return
			}
			require.NoError(t, err)
			assert.Equal(t, tt.wantNext, next)
			assert.Equal(t, tt.wantEvent, event)
		})
	}

	t.Run("5be07a INV-01 返却が終わらせるのは、直前に貸した貸出である", func(t *testing.T) {
		t.Parallel()
		// 根拠: 決まり2「貸せるのは、空きの蔵書だけである」と、決まり3「返せるのは、貸出中の蔵書だけである」。
		var lent, lendRefused, returned, returnRefused int
		rapid.Check(t, func(t *rapid.T) {
			state := available
			var current sharedvo.LoanID // モデルの状態: いまの貸出。ゼロ値なら空き
			t.Repeat(map[string]func(*rapid.T){
				"貸す": func(t *rapid.T) {
					loan := sharedvo.NewLoanIDFromUUID(uuid.UUID(rapid.SliceOfN(rapid.ByteRange(1, 255), 16, 16).Draw(t, "loan")))
					res, err := state.Lend(loan, vo.NewBorrowPermit(memberA), morning)
					if current != (sharedvo.LoanID{}) {
						require.ErrorIs(t, err, item.ErrItemOnLoan)
						lendRefused++
						return
					}
					require.NoError(t, err)
					require.Equal(t, loan, res.Event.Loan())
					state, current = res.Next, loan
					lent++
				},
				"返す": func(t *rapid.T) {
					res, err := state.Return()
					if current == (sharedvo.LoanID{}) {
						require.ErrorIs(t, err, item.ErrItemNotOnLoan)
						returnRefused++
						return
					}
					require.NoError(t, err)
					require.Equal(t, current, res.Event.Loan())
					state, current = res.Next, sharedvo.LoanID{}
					returned++
				},
			})
		})
		for name, count := range map[string]int{"貸出の受理": lent, "貸出の拒否": lendRefused, "返却の受理": returned, "返却の拒否": returnRefused} {
			assert.Positive(t, count, name)
		}
	})
}

func TestRestoreOnLoan(t *testing.T) {
	t.Parallel()
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	loan1 := sharedvo.NewLoanIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f01"))
	tests := []struct {
		id, name, description string
		item                  sharedvo.ItemID
		loan                  sharedvo.LoanID
	}{
		{
			id: "9c41d1", name: "蔵書の ID が無ければ、復元しない",
			description: `Given: 蔵書の ID が無く、貸出の ID はある
When: 貸出中の蔵書を復元する
Then: 内部の誤りとして断る`,
			loan: loan1,
		},
		{
			id: "9c41d2", name: "貸出の ID が無ければ、復元しない",
			description: `Given: 蔵書の ID はあり、貸出の ID が無い
When: 貸出中の蔵書を復元する
Then: 内部の誤りとして断る`,
			item: itemA,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, err := item.RestoreOnLoan(tt.item, tt.loan)
			require.ErrorIs(t, err, item.ErrMissingID)
			assert.Nil(t, got)
		})
	}
}
