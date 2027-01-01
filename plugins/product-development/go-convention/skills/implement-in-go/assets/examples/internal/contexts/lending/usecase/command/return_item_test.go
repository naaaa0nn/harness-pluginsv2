package command_test

import (
	"context"
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/contexts/lending/testsqlcgen"
	"example.com/library/internal/contexts/lending/usecase/command"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// readingItems は、蔵書を読み終えると、時計を at に進める。読むまでは、時計はゼロ値である。
type readingItems struct {
	item.Repository
	at, now time.Time
}

func (r *readingItems) FindByID(ctx context.Context, id sharedvo.ItemID) (item.Item, error) {
	found, err := r.Repository.FindByID(ctx, id)
	r.now = r.at
	return found, err
}

func (r *readingItems) Now() time.Time { return r.now }

func TestReturnItemUsecaseExecute(t *testing.T) {
	t.Parallel()
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	onTime, late := time.Date(2026, 10, 8, 1, 0, 0, 0, time.UTC), time.Date(2026, 10, 20, 1, 0, 0, 0, time.UTC)
	tests := []struct {
		id, name, description string
		given                 func(ctx context.Context, t *testing.T, db integrationtest.Database)
		at                    time.Time
		wantReturns           int // 返したことの件数
		wantSuspensions       int // 貸出停止と、その原因の件数
		wantErr               error
	}{
		{
			id: "f3a901", name: "期限までに返すと、返したことだけが残る",
			description: `Given: 蔵書Aは利用者Aに貸出中
When: 蔵書Aを返す
Then: 貸出中の貸出は無くなり、貸出停止は残らない`,
			at: onTime, given: builders.NewLentItemBuilder(memberA).WithItem(itemA).Build, wantReturns: 1,
		},
		{
			id: "f3a902", name: "空きの蔵書を返しても、何も残らない",
			description: `Given: 蔵書Aは空き
When: 蔵書Aを返す
Then: 貸出中でないので断る`,
			at: onTime, given: func(ctx context.Context, t *testing.T, db integrationtest.Database) { builders.Item(ctx, t, db, itemA) }, wantErr: item.ErrItemNotOnLoan,
		},
		{
			id: "f3a904", name: "遅れて返すと、貸出停止も残る",
			description: `Given: 蔵書Aは利用者Aに貸出中で、返却期限は10月15日である
When: 10月20日に蔵書Aを返す
Then: 返されたことと貸出停止が、一件ずつ残る`,
			at: late, given: builders.NewLentItemBuilder(memberA).WithItem(itemA).Build, wantReturns: 1, wantSuspensions: 1,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			ctx := t.Context()
			tt.given(ctx, t, db)
			loan := vo.NewLoanIDFromUUID(uuid.New())
			if tt.wantErr == nil {
				loan = builders.CurrentLoan(ctx, t, db, itemA)
			}
			manager := tx.NewPostgresManager(db.Client(), slog.New(slog.DiscardHandler))
			items := &readingItems{Repository: repository.NewItemRepository(idgen.NewV7()), at: tt.at}
			sut := command.NewReturnItemUsecase(manager, items, items)

			err := sut.Execute(ctx, command.ReturnItemInput{Item: itemA, Loan: loan})

			require.ErrorIs(t, err, tt.wantErr) // wantErr が nil なら、成功だけを通す
			rows := testsqlcgen.New(db.Reader)
			returns, err := rows.ListItemReturnedForTest(ctx)
			require.NoError(t, err)
			suspensions, err := rows.ListMemberSuspendedForTest(ctx)
			require.NoError(t, err)
			causes, err := rows.ListLateReturnSuspensionsForTest(ctx)
			require.NoError(t, err)
			builders.RequireConsistent(ctx, t, db) // 返されたことがあれば、貸出は返却済みである
			assert.Len(t, returns, tt.wantReturns)
			assert.Len(t, suspensions, tt.wantSuspensions)
			assert.Len(t, causes, tt.wantSuspensions)
		})
	}
}
