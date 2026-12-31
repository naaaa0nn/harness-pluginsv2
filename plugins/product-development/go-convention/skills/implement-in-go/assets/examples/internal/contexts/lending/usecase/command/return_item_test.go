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
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/contexts/lending/testsqlcgen"
	"example.com/library/internal/contexts/lending/usecase/command"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
)

type fixedClock struct{ now time.Time }

func (c fixedClock) Now() time.Time { return c.now }

func TestReturnItemUsecaseExecute(t *testing.T) {
	memberA := vo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	itemA := itemvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	tests := []struct {
		id, name, description string
		given                 func(ctx context.Context, t *testing.T)
		wantActive            int // 貸出中の行の件数
		wantReturns           int // 返した事実の件数
		wantErr               error
		wantSQLState          string // 具体エラーに翻訳しない失敗
	}{
		{
			id: "f3a901", name: "貸出中の蔵書を返すと、空きになる",
			description: `Given: 蔵書Aは利用者Aに貸出中
When: 蔵書Aを返す
Then: 貸出中の行が消え、返した事実が一件残る`,
			given: builders.NewLentItemBuilder(memberA).WithItem(itemA).Build, wantReturns: 1,
		},
		{
			id: "f3a902", name: "空きの蔵書を返しても、何も残らない",
			description: `Given: 蔵書Aは空き
When: 蔵書Aを返す
Then: 貸出中でないので断る`,
			given: func(ctx context.Context, t *testing.T) { builders.Item(ctx, t, itemA) }, wantErr: item.ErrItemNotOnLoan,
		},
		{
			id: "f3a903", name: "返した事実を書けなければ、貸出中のままにする",
			description: `Given: 蔵書Aは利用者Aに貸出中
And: 返した事実の表が、書き込みを拒む
When: 蔵書Aを返す
Then: 内部の誤りとして断り、蔵書Aは貸出中のままである`,
			given: func(ctx context.Context, t *testing.T) {
				builders.NewLentItemBuilder(memberA).WithItem(itemA).Build(ctx, t)
				_, err := suite.Reader.Exec(ctx, "ALTER TABLE loan_return ADD CONSTRAINT refuse_for_test CHECK (false)")
				require.NoError(t, err)
				t.Cleanup(func() {
					_, err := suite.Reader.Exec(context.WithoutCancel(ctx), "ALTER TABLE loan_return DROP CONSTRAINT refuse_for_test")
					require.NoError(t, err)
				})
			},
			wantActive: 1, wantSQLState: "23514",
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			ctx := t.Context()
			tt.given(ctx, t)
			manager := tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler))
			sut := command.NewReturnItemUsecase(manager, repository.NewItemRepository(fixedClock{time.Date(2026, 10, 8, 1, 0, 0, 0, time.UTC)}))

			err := sut.Execute(ctx, itemA)

			if tt.wantSQLState != "" {
				require.Equal(t, tt.wantSQLState, rdb.SQLState(err))
			} else {
				require.ErrorIs(t, err, tt.wantErr) // wantErr が nil なら、成功だけを通す
			}
			rows := testsqlcgen.New(suite.Reader)
			active, err := rows.ListActiveLoansForTest(ctx)
			require.NoError(t, err)
			returns, err := rows.ListLoanReturnsForTest(ctx)
			require.NoError(t, err)
			assert.Len(t, active, tt.wantActive)
			assert.Len(t, returns, tt.wantReturns)
		})
	}
}
