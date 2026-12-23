package lending_test

// BDD の資料: docs/lending/業務知識.md

import (
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/go-test-convention/examples/lending"
)

func TestBorrower_Borrow(t *testing.T) {
	t.Parallel()

	// 表で使う冊数。生成の条件は Count のテストが確かめるので、ここで失敗するなら表以前の問題である。
	none, err := lending.NewCount(0)
	require.NoError(t, err)
	one, err := lending.NewCount(1)
	require.NoError(t, err)
	two, err := lending.NewCount(2)
	require.NoError(t, err)
	four, err := lending.NewCount(4)
	require.NoError(t, err)
	five, err := lending.NewCount(5)
	require.NoError(t, err)

	tests := []struct {
		id          string
		name        string
		description string
		lent        lending.Count  // Given: 借りている冊数
		overdue     lending.Count  // Given: 延滞の貸出の冊数
		lentAt      lending.LentAt // When:  貸出の時点
		wantDueDay  time.Time      // Then:  返却期限の日（取り出した値）
		wantErr     error          // Then:  nil なら借りられる
	}{
		{
			id:   "BDD-LENDING-001",
			name: "延滞の無い利用者が本を借りると貸出中の貸出が生まれる",
			description: `Given: 利用者 U-0001 は本を1冊も借りていない
  And: 利用者 U-0001 の延滞の貸出は無い
When: 利用者 U-0001 が2026年10月1日 10:00に本を借りる
Then: 貸出中の貸出が生まれる
  And: 返却期限は2026年10月15日である`,
			lent:       none,
			overdue:    none,
			lentAt:     lending.NewLentAt(time.Date(2026, 10, 1, 10, 0, 0, 0, time.UTC)),
			wantDueDay: time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC),
		},
		{
			id:   "BDD-LENDING-002",
			name: "4冊借りている利用者は5冊目を借りられる",
			description: `Given: 利用者 U-0001 は貸出中の本を4冊借りている
  And: 利用者 U-0001 の延滞の貸出は無い
When: 利用者 U-0001 が2026年10月1日 10:00に本を借りる
Then: 貸出中の貸出が生まれる
  And: 返却期限は2026年10月15日である`,
			lent:       four,
			overdue:    none,
			lentAt:     lending.NewLentAt(time.Date(2026, 10, 1, 10, 0, 0, 0, time.UTC)),
			wantDueDay: time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC),
		},
		{
			id:   "BDD-LENDING-003",
			name: "5冊借りている利用者は6冊目を借りられない",
			description: `Given: 利用者 U-0001 は貸出中の本を5冊借りている
  And: 利用者 U-0001 の延滞の貸出は無い
When: 利用者 U-0001 が2026年10月1日 10:00に本を借りる
Then: 貸出は生まれない
  NOTE: Rule: 貸出上限に達している利用者が本を借りる
    Reason: 一人の貸出中と延滞の貸出は5冊を超えない`,
			lent:    five,
			overdue: none,
			lentAt:  lending.NewLentAt(time.Date(2026, 10, 1, 10, 0, 0, 0, time.UTC)),
			wantErr: lending.ErrLoanLimitReached,
		},
		{
			id:   "BDD-LENDING-004",
			name: "延滞の貸出がある利用者は本を借りられない",
			description: `Given: 利用者 U-0002 は延滞の貸出を1冊持っている
  And: 利用者 U-0002 の借りている冊数は1冊である
When: 利用者 U-0002 が2026年10月20日 10:00に本を借りる
Then: 貸出は生まれない
  NOTE: Rule: 延滞の貸出がある利用者が本を借りる
    Reason: 返していない延滞がある利用者には新しい本を貸さない`,
			lent:    one,
			overdue: one,
			lentAt:  lending.NewLentAt(time.Date(2026, 10, 20, 10, 0, 0, 0, time.UTC)),
			wantErr: lending.ErrUserHasOverdue,
		},
		{
			id:   "7c2e19",
			name: "2冊借りている利用者は3冊目を借りられる",
			description: `Given: 利用者は貸出中の本を2冊借りている
  And: 利用者の延滞の貸出は無い
When: 利用者が2026年10月1日 10:00に本を借りる
Then: 貸出中の貸出が生まれる
  And: 返却期限は2026年10月15日である`,
			lent:       two,
			overdue:    none,
			lentAt:     lending.NewLentAt(time.Date(2026, 10, 1, 10, 0, 0, 0, time.UTC)),
			wantDueDay: time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC),
		},
	}

	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()

			borrower := lending.NewBorrower(lending.NewStanding(tt.lent, tt.overdue))

			got, err := borrower.Borrow(tt.lentAt)
			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
				assert.Zero(t, got)
				return
			}
			require.NoError(t, err)
			assert.Equal(t, tt.wantDueDay, got.Due().Day())
		})
	}
}
