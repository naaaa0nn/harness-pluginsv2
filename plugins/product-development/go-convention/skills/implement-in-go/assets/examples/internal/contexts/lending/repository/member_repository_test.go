package repository_test

import (
	"context"
	"log/slog"
	"testing"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/member"
	membervo "example.com/library/internal/contexts/lending/domain/member/vo"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

func TestMemberRepositoryFindByID(t *testing.T) {
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	memberB := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f12"))
	two, err := membervo.NewLentCount(2)
	require.NoError(t, err)
	lentTwo, err := member.Restore(memberA, two)
	require.NoError(t, err)
	tests := []struct {
		id, name, description string
		member                sharedvo.MemberID
		want                  member.Member
		wantErr               error
	}{
		{
			id: "8e5b20", name: "いま借りている冊数だけを数える",
			description: `Given: 利用者Aは2冊借りていて、別の1冊は返している
  And: 利用者Bも1冊借りている
When: 利用者Aを読む
Then: 冊数は2冊である`,
			member: memberA, want: lentTwo,
		},
		{
			id: "8e5b21", name: "登録の無い利用者は、存在しないと返す",
			description: `Given: 利用者Cは登録されていない
When: 利用者Cを読む
Then: 存在しないと返す`,
			member: sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f22")), wantErr: errors.ErrNotFound,
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			ctx := t.Context()
			builders.NewLentItemBuilder(memberA).Build(ctx, t)
			builders.NewLentItemBuilder(memberA).Build(ctx, t)
			builders.NewLentItemBuilder(memberA).BuildReturned(ctx, t) // 数えてはいけない行
			builders.NewLentItemBuilder(memberB).Build(ctx, t)         // 数えてはいけない行
			manager := tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler))

			got, err := manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (member.Member, error) {
				return repository.NewMemberRepository().FindByID(ctx, tt.member)
			})
			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
				return
			}
			require.NoError(t, err)
			assert.Equal(t, tt.want, got)
		})
	}
}
