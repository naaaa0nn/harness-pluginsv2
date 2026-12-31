package repository_test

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
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/integrationtest/dbassert"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

type fixedClock struct{ now time.Time }

func (c fixedClock) Now() time.Time { return c.now }

// lendingRows は、貸出に関わる三つの表の全行である。
type lendingRows struct {
	loans   []testsqlcgen.Loan
	active  []testsqlcgen.ActiveLoan
	returns []testsqlcgen.LoanReturn
}

func readLendingRows(ctx context.Context, t *testing.T) lendingRows {
	t.Helper()
	q := testsqlcgen.New(suite.Reader)
	loans, err := q.ListLoansForTest(ctx)
	require.NoError(t, err)
	active, err := q.ListActiveLoansForTest(ctx)
	require.NoError(t, err)
	returns, err := q.ListLoanReturnsForTest(ctx)
	require.NoError(t, err)
	return lendingRows{loans, active, returns}
}

func TestItemRepositoryApply(t *testing.T) {
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	loan1 := sharedvo.NewLoanIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f01"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	lentAt := time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)
	returnedAt := time.Date(2026, 10, 8, 1, 0, 0, 0, time.UTC)
	rowItem, rowLoan, rowMember := rdb.UUIDColumn(itemA.Value()), rdb.UUIDColumn(loan1.Value()), rdb.UUIDColumn(memberA.Value())
	loans := []testsqlcgen.Loan{{LoanID: rowLoan, ItemID: rowItem, MemberID: rowMember, LentAt: lentAt, DueOn: time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC)}}
	sut := repository.NewItemRepository(fixedClock{returnedAt})
	manager := tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler))

	tests := []struct {
		id, name, description string
		given                 func(ctx context.Context, t *testing.T)
		when                  func(ctx context.Context, item item.Item) error
		want                  lendingRows
	}{
		{
			id: "4b7d01", name: "貸すと、貸した事実と貸出中の行が残る",
			description: `Given: 蔵書Aは空き
When: 利用者Aに10月1日に貸す
Then: 貸した事実が残り、蔵書Aは貸出中である`,
			given: func(ctx context.Context, t *testing.T) {
				builders.Member(ctx, t, memberA)
				builders.Item(ctx, t, itemA)
			},
			when: func(ctx context.Context, item item.Item) error {
				res, err := item.Lend(loan1, vo.NewBorrowPermit(memberA), itemvo.NewLentAt(lentAt))
				if err != nil {
					return err
				}
				return sut.ApplyLent(ctx, res.Event)
			},
			want: lendingRows{loans: loans, active: []testsqlcgen.ActiveLoan{{ItemID: rowItem, LoanID: rowLoan, MemberID: rowMember}}},
		},
		{
			id: "4b7d02", name: "返すと、貸出中の行が消え、返した事実が残る",
			description: `Given: 蔵書Aは利用者Aに貸出中
When: 蔵書Aを返す
Then: 貸した事実と返した事実が残り、蔵書Aは貸出中でない`,
			given: builders.NewLentItemBuilder(memberA).WithItem(itemA).WithLoan(loan1).WithLentAt(lentAt).Build,
			when: func(ctx context.Context, item item.Item) error {
				res, err := item.Return()
				if err != nil {
					return err
				}
				return sut.ApplyReturned(ctx, res.Event)
			},
			want: lendingRows{loans: loans, returns: []testsqlcgen.LoanReturn{{LoanID: rowLoan, ReturnedAt: returnedAt}}},
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t) // 全テーブルを空にする
			ctx := t.Context()
			tt.given(ctx, t)
			others := dbassert.RowDigestsExcept(t, suite.Reader, "loan", "active_loan", "loan_return")

			_, err := manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (struct{}, error) {
				item, err := sut.FindByID(ctx, itemA)
				if err != nil {
					return struct{}{}, err
				}
				return struct{}{}, tt.when(ctx, item)
			})

			require.NoError(t, err)
			assert.Equal(t, tt.want, readLendingRows(ctx, t))
			assert.Equal(t, others, dbassert.RowDigestsExcept(t, suite.Reader, "loan", "active_loan", "loan_return"))
		})
	}
}

func TestItemRepositoryFindByID(t *testing.T) {
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	loan1 := sharedvo.NewLoanIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f01"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	available, err := item.RestoreAvailable(itemA)
	require.NoError(t, err)
	lentItem := builders.NewLentItemBuilder(memberA).WithItem(itemA).WithLoan(loan1)
	sut := repository.NewItemRepository(fixedClock{})
	manager := tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler))

	tests := []struct {
		id, name, description string
		given                 func(ctx context.Context, t *testing.T)
		want                  item.Item
		wantErr               error
	}{
		{
			id: "6d3a10", name: "返した蔵書は、空きとして復元する",
			description: `Given: 蔵書Aは借りて返されている
When: 蔵書Aを読む
Then: 空きである`,
			given: lentItem.BuildReturned, want: available,
		},
		{
			id: "6d3a11", name: "無い蔵書は、存在しないと返す",
			description: `Given: 蔵書Aは登録されていない
When: 蔵書Aを読む
Then: 存在しないと返す`,
			given: func(context.Context, *testing.T) {}, wantErr: errors.ErrNotFound,
		},
		{
			id: "6d3a12", name: "返したのに貸出中の行が残る記録は、内部エラーにする",
			description: `Given: 蔵書Aの貸出に、返した事実と貸出中の行がどちらもある
When: 蔵書Aを読む
Then: 保存値の破損として返す`,
			given: func(ctx context.Context, t *testing.T) {
				lentItem.Build(ctx, t)
				// 本番の書き込みでは作れない行なので、直接入れる。
				_, err := suite.Reader.Exec(ctx, "INSERT INTO loan_return (loan_id, returned_at) VALUES ($1, now())", loan1.Value().String())
				require.NoError(t, err)
			},
			wantErr: errors.ErrStoredValue,
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			tt.given(t.Context(), t)
			got, err := manager.Run(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (item.Item, error) {
				return sut.FindByID(ctx, itemA)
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

func TestLendingFactsStay(t *testing.T) {
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	tests := []struct {
		id, name, description string
		sql                   string
	}{
		{
			id: "4b7d21", name: "貸した事実は、書き換えられない",
			description: `Given: 蔵書を貸して返した記録がある
When: アプリのロールで、貸した日時を書き換える
Then: DB が権限の不足で拒む`,
			sql: "UPDATE loan SET lent_at = now()",
		},
		{
			id: "4b7d22", name: "貸した事実は、消せない",
			description: `Given: 蔵書を貸して返した記録がある
When: アプリのロールで、貸した事実を消す
Then: DB が権限の不足で拒む`,
			sql: "DELETE FROM loan",
		},
		{
			id: "4b7d23", name: "返した事実は、書き換えられない",
			description: `Given: 蔵書を貸して返した記録がある
When: アプリのロールで、返した日時を書き換える
Then: DB が権限の不足で拒む`,
			sql: "UPDATE loan_return SET returned_at = now()",
		},
		{
			id: "4b7d24", name: "返した事実は、消せない",
			description: `Given: 蔵書を貸して返した記録がある
When: アプリのロールで、返した事実を消す
Then: DB が権限の不足で拒む`,
			sql: "DELETE FROM loan_return",
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			builders.NewLentItemBuilder(memberA).BuildReturned(t.Context(), t)

			_, err := suite.Database.Client().Exec(t.Context(), tt.sql)

			require.Equal(t, "42501", rdb.SQLState(err))
		})
	}
}
