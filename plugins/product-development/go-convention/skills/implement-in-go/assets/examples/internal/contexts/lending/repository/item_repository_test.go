package repository_test

import (
	"bytes"
	"context"
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/item"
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

// lendingRows は、貸出に関わる三つの表の全行と、まだ返していない貸出である。
type lendingRows struct {
	loans     []testsqlcgen.Loan
	returns   []testsqlcgen.LoanReturn
	penalties []testsqlcgen.LoanPenalty
	open      []testsqlcgen.Loan
}

func readLendingRows(ctx context.Context, t *testing.T) lendingRows {
	t.Helper()
	q := testsqlcgen.New(suite.Reader)
	loans, err := q.ListLoansForTest(ctx)
	require.NoError(t, err)
	returns, err := q.ListLoanReturnsForTest(ctx)
	require.NoError(t, err)
	penalties, err := q.ListLoanPenaltiesForTest(ctx)
	require.NoError(t, err)
	open, err := q.ListOpenLoansForTest(ctx)
	require.NoError(t, err)
	return lendingRows{loans, returns, penalties, open}
}

func TestItemRepositoryApply(t *testing.T) {
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	lentAt := time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)
	rowItem, rowMember := rdb.UUIDColumn(itemA.Value()), rdb.UUIDColumn(memberA.Value())
	loans := []testsqlcgen.Loan{{ItemID: rowItem, LoanNo: 1, MemberID: rowMember, LentAt: lentAt, DueOn: time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC)}}
	sut := repository.NewItemRepository(slog.New(slog.DiscardHandler))
	manager := tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler))

	giveBack := func(at time.Time) func(context.Context, item.Item) error {
		return func(ctx context.Context, item item.Item) error {
			returned, err := item.Return(vo.NewReturnedAt(at))
			if err != nil {
				return err
			}
			return sut.ApplyReturned(ctx, returned)
		}
	}
	onTime := time.Date(2026, 10, 8, 1, 0, 0, 0, time.UTC)
	late := time.Date(2026, 10, 20, 1, 0, 0, 0, time.UTC)

	tests := []struct {
		id, name, description string
		given                 func(ctx context.Context, t *testing.T)
		when                  func(ctx context.Context, item item.Item) error
		want                  lendingRows
	}{
		{
			id: "4b7d01", name: "貸すと、貸したことが残る",
			description: `Given: 蔵書Aは空き
When: 利用者Aに10月1日に貸す
Then: 一回目の貸出として残り、返却期限は10月15日である`,
			given: func(ctx context.Context, t *testing.T) {
				builders.Member(ctx, t, memberA)
				builders.Item(ctx, t, itemA)
			},
			when: func(ctx context.Context, item item.Item) error {
				lent, err := item.Lend(event.NewBorrowed(memberA, itemA, vo.NewLentAt(lentAt)))
				if err != nil {
					return err
				}
				return sut.ApplyLent(ctx, lent)
			},
			want: lendingRows{loans: loans, open: loans},
		},
		{
			id: "4b7d02", name: "返すと、返したことが残る",
			description: `Given: 蔵書Aは利用者Aに貸出中
When: 10月8日に蔵書Aを返す
Then: 貸したことと返したことが残り、罰則は残らない`,
			given: builders.NewLentItemBuilder(memberA).WithItem(itemA).WithLentAt(lentAt).Build,
			when:  giveBack(onTime),
			want:  lendingRows{loans: loans, returns: []testsqlcgen.LoanReturn{{ItemID: rowItem, LoanNo: 1, ReturnedAt: onTime}}},
		},
		{
			id: "4b7d03", name: "遅れて返すと、罰則も残る",
			description: `Given: 蔵書Aは利用者Aに貸出中で、返却期限は10月15日である
When: 10月20日に蔵書Aを返す
Then: 罰則期間の最後の日として、10月27日が残る`,
			given: builders.NewLentItemBuilder(memberA).WithItem(itemA).WithLentAt(lentAt).Build,
			when:  giveBack(late),
			want: lendingRows{
				loans: loans, returns: []testsqlcgen.LoanReturn{{ItemID: rowItem, LoanNo: 1, ReturnedAt: late}},
				penalties: []testsqlcgen.LoanPenalty{{ItemID: rowItem, LoanNo: 1, LastDay: time.Date(2026, 10, 27, 0, 0, 0, 0, time.UTC)}},
			},
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t) // 全テーブルを空にする
			ctx := t.Context()
			tt.given(ctx, t)
			others := dbassert.RowDigestsExcept(t, suite.Reader, "loan", "loan_return", "loan_penalty")

			_, err := manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (struct{}, error) {
				item, err := sut.FindByID(ctx, itemA)
				if err != nil {
					return struct{}{}, err
				}
				return struct{}{}, tt.when(ctx, item)
			})

			require.NoError(t, err)
			assert.Equal(t, tt.want, readLendingRows(ctx, t))
			assert.Equal(t, others, dbassert.RowDigestsExcept(t, suite.Reader, "loan", "loan_return", "loan_penalty"))
		})
	}
}

func TestItemRepositoryFindByID(t *testing.T) {
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	lentAt, returnedAt := vo.NewLentAt(time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)), vo.NewReturnedAt(time.Date(2026, 10, 20, 1, 0, 0, 0, time.UTC))
	first := event.NewLent(itemA, vo.FirstLoanNumber(), memberA, lentAt, lentAt.Due())
	early := vo.NewReturnedAt(lentAt.Value().Add(-time.Hour))
	returned, _ := item.Restore(itemA, event.NewHistory([]event.Lent{first}, []event.Returned{event.NewReturned(itemA, vo.FirstLoanNumber(), returnedAt)}))
	reversed, _ := item.Restore(itemA, event.NewHistory([]event.Lent{first}, []event.Returned{event.NewReturned(itemA, vo.FirstLoanNumber(), early)}))
	lentItem := builders.NewLentItemBuilder(memberA).WithItem(itemA).WithReturnedAt(returnedAt.Value())
	manager := tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler))

	tests := []struct {
		id, name, description string
		given                 func(ctx context.Context, t *testing.T)
		want                  item.Item
		wantErr               error
		wantLog               string // 人が確かめるために残すログ
	}{
		{
			id: "6d3a10", name: "返した蔵書は、空きとして復元する",
			description: `Given: 蔵書Aは借りて返されている
When: 蔵書Aを読む
Then: 空きである`,
			given: lentItem.BuildReturned, want: returned,
		},
		{
			id: "6d3a11", name: "無い蔵書は、存在しないと返す",
			description: `Given: 蔵書Aは登録されていない
When: 蔵書Aを読む
Then: 存在しないと返す`,
			given: func(context.Context, *testing.T) {}, wantErr: errors.ErrNotFound,
		},
		{
			id: "6d3a12", name: "おかしい記録からも復元し、おかしい所をログに残す",
			description: `Given: 蔵書Aを、貸した時刻より前に返した記録がある
When: 蔵書Aを読む
Then: 空きとして復元し、時刻の逆転をログに残す`,
			given: func(ctx context.Context, t *testing.T) {
				lentItem.Build(ctx, t)
				// 本番の書き込みでは作れない行なので、直接入れる。
				_, err := suite.Reader.Exec(ctx, "INSERT INTO loan_return SELECT item_id, loan_no, $1 FROM loan", early.Value())
				require.NoError(t, err)
			},
			want: reversed, wantLog: `"loan_no":1,"problem":"time_reversed"`,
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			tt.given(t.Context(), t)
			var logs bytes.Buffer
			sut := repository.NewItemRepository(slog.New(slog.NewJSONHandler(&logs, nil)))
			got, err := manager.Run(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (item.Item, error) {
				return sut.FindByID(ctx, itemA)
			})
			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
				return
			}
			require.NoError(t, err)
			assert.Equal(t, tt.want, got)
			if tt.wantLog == "" {
				assert.Empty(t, logs.String())
				return
			}
			assert.Contains(t, logs.String(), tt.wantLog)
		})
	}
}

func TestItemRepositoryApplyLentRefusesBrokenNumber(t *testing.T) {
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	lentItem := builders.NewLentItemBuilder(memberA).WithItem(itemA)
	lentAt := vo.NewLentAt(time.Date(2026, 10, 9, 1, 0, 0, 0, time.UTC))
	second := vo.FirstLoanNumber().Next()
	manager := tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler))
	sut := repository.NewItemRepository(slog.New(slog.DiscardHandler))
	tests := []struct {
		id, name, description string
		given                 func(ctx context.Context, t *testing.T)
		number                vo.LoanNumber
	}{
		{
			id: "4b7d11", name: "返していない蔵書を、番号を進めて貸すことは、DB が拒む",
			description: `Given: 蔵書Aの一回目の貸出は、返されていない
When: 蔵書が空きかを確かめずに、二回目の貸出を保存する
Then: 内部の誤りになり、貸出は増えない`,
			given: lentItem.Build, number: second,
		},
		{
			id: "4b7d12", name: "貸出の番号を飛ばすことは、DB が拒む",
			description: `Given: 蔵書Aの一回目の貸出は、返されている
When: 三回目の貸出として保存する
Then: 内部の誤りになり、貸出は増えない`,
			given: lentItem.BuildReturned, number: second.Next(),
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			tt.given(t.Context(), t)
			before := readLendingRows(t.Context(), t)

			_, err := manager.Run(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (struct{}, error) {
				return struct{}{}, sut.ApplyLent(ctx, event.NewLent(itemA, tt.number, memberA, lentAt, lentAt.Due()))
			})

			require.Equal(t, "23503", rdb.SQLState(err))
			require.Equal(t, errors.ErrInternal, errors.KindOf(err)) // ドメインを通れば起きないので、業務の拒否に見せない
			assert.Equal(t, before, readLendingRows(t.Context(), t))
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
			id: "4b7d21", name: "貸したことは、書き換えられない",
			description: `Given: 蔵書を貸して返した記録がある
When: アプリのロールで、貸した日時を書き換える
Then: DB が権限の不足で拒む`,
			sql: "UPDATE loan SET lent_at = now()",
		},
		{
			id: "4b7d22", name: "貸したことは、消せない",
			description: `Given: 蔵書を貸して返した記録がある
When: アプリのロールで、貸したことを消す
Then: DB が権限の不足で拒む`,
			sql: "DELETE FROM loan",
		},
		{
			id: "4b7d23", name: "返したことは、書き換えられない",
			description: `Given: 蔵書を貸して返した記録がある
When: アプリのロールで、返した日時を書き換える
Then: DB が権限の不足で拒む`,
			sql: "UPDATE loan_return SET returned_at = now()",
		},
		{
			id: "4b7d24", name: "返したことは、消せない",
			description: `Given: 蔵書を貸して返した記録がある
When: アプリのロールで、返したことを消す
Then: DB が権限の不足で拒む`,
			sql: "DELETE FROM loan_return",
		},
		{
			id: "4b7d25", name: "決まった罰則は、書き換えられない",
			description: `Given: 蔵書を遅れて返した記録がある
When: アプリのロールで、罰則期間の最後の日を書き換える
Then: DB が権限の不足で拒む`,
			sql: "UPDATE loan_penalty SET last_day = now()",
		},
		{
			id: "4b7d26", name: "決まった罰則は、消せない",
			description: `Given: 蔵書を遅れて返した記録がある
When: アプリのロールで、罰則を消す
Then: DB が権限の不足で拒む`,
			sql: "DELETE FROM loan_penalty",
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			builders.NewLentItemBuilder(memberA).WithReturnedAt(time.Date(2026, 10, 20, 1, 0, 0, 0, time.UTC)).BuildReturned(t.Context(), t)

			_, err := suite.Database.Client().Exec(t.Context(), tt.sql)

			require.Equal(t, "42501", rdb.SQLState(err))
		})
	}
}
