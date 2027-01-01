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
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

func TestBorrowerRepositoryFindByID(t *testing.T) {
	t.Parallel()
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	memberB := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f12"))
	morning := func(day int) time.Time { return time.Date(2026, 10, day, 1, 0, 0, 0, time.UTC) }
	due := vo.NewDue(time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC)) // builders の既定の貸出の期限
	until := vo.NewSuspendedUntil(time.Date(2026, 10, 29, 0, 0, 0, 0, time.UTC))
	lent := builders.NewLentItemBuilder(memberA).Build
	returned := func(day int) func(context.Context, *testing.T, integrationtest.Database) {
		return builders.NewLentItemBuilder(memberA).WithReturnedAt(morning(day)).BuildReturned
	}
	tests := []struct {
		id, name, description string
		given                 []func(context.Context, *testing.T, integrationtest.Database)
		want                  borrower.Borrower
		wantErr               error
	}{
		{
			id: "8e5b20", name: "その利用者の、貸出中の期限と、最も遅い貸出停止だけを読む",
			description: `Given: 利用者Aは2冊借りていて、別の1冊は期限どおりに、ほかの2冊は10月22日と10月20日に遅れて返している
And: 利用者Bは1冊借りていて、もう1冊を10月25日に遅れて返している
When: 利用者Aを読む
Then: 貸出中の期限は2件で、貸出停止の最後の日は10月29日である`,
			given: []func(context.Context, *testing.T, integrationtest.Database){
				lent, builders.NewLentItemBuilder(memberA).Build, returned(8), returned(22), returned(20),
				builders.NewLentItemBuilder(memberB).Build, builders.NewLentItemBuilder(memberB).WithReturnedAt(morning(25)).BuildReturned,
			},
			want: borrower.NewBorrower(memberA, []vo.Due{due, due}, &until),
		},
		{
			id: "8e5b22", name: "何も借りておらず、停止されたことも無い利用者を読む",
			description: `Given: 利用者Aは登録しただけである
When: 利用者Aを読む
Then: 貸出中の期限も、貸出停止も無い`,
			given: []func(context.Context, *testing.T, integrationtest.Database){func(ctx context.Context, t *testing.T, db integrationtest.Database) {
				builders.Member(ctx, t, db, memberA)
			}},
			want: borrower.NewBorrower(memberA, nil, nil),
		},
		{
			id: "8e5b21", name: "登録の無い利用者は、存在しないと返す",
			description: `Given: 利用者Aは登録されていない
When: 利用者Aを読む
Then: 存在しないと返す`,
			wantErr: errors.ErrNotFound,
		},
		{
			id: "8e5b23", name: "貸した記録の無い貸出があれば、内部の誤りにする",
			description: `Given: 利用者Aの貸出中の貸出に、貸した記録が無い
When: 利用者Aを読む
Then: 保存値の誤りとして失敗する`,
			given: []func(context.Context, *testing.T, integrationtest.Database){lent, func(ctx context.Context, t *testing.T, db integrationtest.Database) {
				_, err := db.Reader.Exec(ctx, "DELETE FROM item_lent") // 本番の書き込みでは作れない
				require.NoError(t, err)
			}},
			wantErr: errors.ErrStoredValue,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			for _, given := range tt.given {
				given(t.Context(), t, db)
			}
			manager := tx.NewPostgresManager(db.Client(), slog.New(slog.DiscardHandler))

			got, err := manager.Run(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (borrower.Borrower, error) {
				return repository.NewBorrowerRepository().FindByID(ctx, memberA)
			})
			require.ErrorIs(t, err, tt.wantErr)
			assert.Equal(t, tt.want, got)
		})
	}
}
