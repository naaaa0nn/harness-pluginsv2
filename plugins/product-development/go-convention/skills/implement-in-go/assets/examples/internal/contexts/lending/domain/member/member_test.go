package member_test

// BDD の資料: docs/lending/問題設定.md

import (
	"testing"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/member"
	membervo "example.com/library/internal/contexts/lending/domain/member/vo"
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

func TestMemberBorrow(t *testing.T) {
	t.Parallel()
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	tests := []struct {
		id, name, description string
		lent                  int // Given: 借りている冊数
		wantErr               error
	}{
		{
			id: "BDD-LENDING-002", name: "9冊借りている利用者は、10冊目を借りられる",
			description: `Given: 利用者Aは9冊借りている
When: 利用者Aがもう一冊借りる
Then: 許可が出て、10冊になる`,
			lent: 9,
		},
		{
			id: "BDD-LENDING-003", name: "10冊借りている利用者は、11冊目を借りられない",
			description: `Given: 利用者Aは10冊借りている
When: 利用者Aがもう一冊借りる
Then: 上限で断る`,
			lent: 10, wantErr: member.ErrLoanLimit,
		},
		{
			id: "a81f30", name: "上限を超えた記録がある利用者も借りられない",
			description: `Given: 上限を決める前の記録で、利用者Aは11冊借りている
When: 利用者Aがもう一冊借りる
Then: 上限で断る`,
			lent: 11, wantErr: member.ErrLoanLimit,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			lent, err := membervo.NewLentCount(tt.lent)
			require.NoError(t, err)

			current, err := member.Restore(memberA, lent)
			require.NoError(t, err)
			got, err := current.Borrow()
			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
				assert.Zero(t, got)
				return
			}
			require.NoError(t, err)
			next, err := membervo.NewLentCount(tt.lent + 1)
			require.NoError(t, err)
			want, err := member.Restore(memberA, next)
			require.NoError(t, err)
			assert.Equal(t, want, got.Next)
			assert.Equal(t, vo.NewBorrowPermit(memberA), got.Permit)
		})
	}
}

func TestRestore(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		member                sharedvo.MemberID
		wantErr               error
	}{
		{
			id: "c4e07b", name: "ID の無い利用者は、復元できない",
			description: `Given: 利用者の ID が空である
When: 利用者を復元する
Then: 断る`,
			wantErr: member.ErrMissingID,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, err := member.Restore(tt.member, membervo.LentCount{})
			require.ErrorIs(t, err, tt.wantErr)
			assert.Zero(t, got)
		})
	}
}
