package repository_test

import (
	"context"
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/borrower"
	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

func TestBorrowerRepositoryFindByID(t *testing.T) {
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	memberB := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f12"))
	lent := func() event.Lent {
		at := vo.NewLentAt(time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC))
		return event.NewLent(sharedvo.NewItemIDFromUUID(uuid.New()), vo.FirstLoanNumber(), memberA, at, at.Due())
	}
	late := lent()
	returned := event.NewLateReturned(late.Item(), late.Number(), vo.NewReturnedAt(time.Date(2026, 10, 20, 1, 0, 0, 0, time.UTC)), vo.NewPenalty(time.Date(2026, 10, 27, 0, 0, 0, 0, time.UTC)))
	want := borrower.Restore(memberA, event.NewHistory([]event.Lent{lent(), lent(), late}, []event.Returned{returned}))
	tests := []struct {
		id, name, description string
		member                sharedvo.MemberID
		want                  borrower.Borrower
		wantErr               error
	}{
		{
			id: "8e5b20", name: "その利用者の、返していない貸出と罰則期間だけを読む",
			description: `Given: 利用者Aは2冊借りていて、別の1冊は期限どおりに、もう1冊は10月20日に遅れて返している
And: 利用者Bは1冊借りていて、もう1冊を遅れて返している
When: 利用者Aを読む
Then: 返していない貸出は2件で、罰則期間の最後の日は10月27日である`,
			member: memberA, want: want,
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
			builders.NewLentItemBuilder(memberA).BuildReturned(ctx, t)
			builders.NewLentItemBuilder(memberA).WithReturnedAt(time.Date(2026, 10, 20, 1, 0, 0, 0, time.UTC)).BuildReturned(ctx, t)
			// 読んではいけない行
			builders.NewLentItemBuilder(memberB).Build(ctx, t)
			builders.NewLentItemBuilder(memberB).WithReturnedAt(time.Date(2026, 10, 21, 1, 0, 0, 0, time.UTC)).BuildReturned(ctx, t)
			manager := tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler))

			got, err := manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (borrower.Borrower, error) {
				return repository.NewBorrowerRepository().FindByID(ctx, tt.member)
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
