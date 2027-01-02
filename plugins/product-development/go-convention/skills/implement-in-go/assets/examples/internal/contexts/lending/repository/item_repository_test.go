package repository_test

// BDD の資料: docs/lending/問題設定.md

import (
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
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/integrationtest/dbassert"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// lendingRows は、貸出に関わる五つの表の全行である。
type lendingRows struct {
	loans       []testsqlcgen.Loan
	lents       []testsqlcgen.ItemLent
	returns     []testsqlcgen.ItemReturned
	suspensions []testsqlcgen.MemberSuspended
	causes      []testsqlcgen.LateReturnSuspension
}

func readLendingRows(ctx context.Context, t *testing.T, db integrationtest.Database) lendingRows {
	t.Helper()
	q := testsqlcgen.New(db.Reader)
	loans, err := q.ListLoansForTest(ctx)
	require.NoError(t, err)
	lents, err := q.ListItemLentForTest(ctx)
	require.NoError(t, err)
	returns, err := q.ListItemReturnedForTest(ctx)
	require.NoError(t, err)
	suspensions, err := q.ListMemberSuspendedForTest(ctx)
	require.NoError(t, err)
	causes, err := q.ListLateReturnSuspensionsForTest(ctx)
	require.NoError(t, err)
	return lendingRows{loans, lents, returns, suspensions, causes}
}

// fixedID は、いつも同じ ID を返す。
type fixedID struct{ id uuid.UUID }

func (f fixedID) NewID() uuid.UUID { return f.id }

func TestItemRepositoryApply(t *testing.T) {
	t.Parallel()
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	newID := uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f41") // 保存する時に付ける ID
	lentAt := time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)
	onTime, late := time.Date(2026, 10, 8, 1, 0, 0, 0, time.UTC), time.Date(2026, 10, 20, 1, 0, 0, 0, time.UTC)
	rowItem, rowMember, rowNew := rdb.UUIDColumn(itemA.Value()), rdb.UUIDColumn(memberA.Value()), rdb.UUIDColumn(newID)
	sut := repository.NewItemRepository(fixedID{newID})
	tables := []string{"loan", "item_lent", "item_returned", "member_suspended", "late_return_suspension"}

	tests := []struct {
		id, name, description string
		returnedAt            time.Time // ゼロなら、返さずに貸す
		want                  func(before lendingRows) lendingRows
	}{
		{
			id: "4b7d01", name: "貸すと、貸出が始まり、貸したことが残る",
			description: `Given: 蔵書Aは空き
When: 利用者Aに10月1日に貸す
Then: 貸出中の貸出が一件でき、貸したことと、返却期限の10月15日が残る`,
			want: func(lendingRows) lendingRows {
				return lendingRows{
					loans: []testsqlcgen.Loan{{LoanID: rowNew, ItemID: rowItem, MemberID: rowMember, Status: "on_loan"}},
					lents: []testsqlcgen.ItemLent{{LoanID: rowNew, LentAt: lentAt, DueOn: time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC)}},
				}
			},
		},
		{
			id: "BDD-LENDING-025", name: "返した後も、だれに貸し、いつ返されたかが残る",
			description: `Given: 蔵書Aは、10月1日に利用者Aが借りた
When: 10月8日に蔵書Aを返す
Then: 10月1日に利用者Aへ貸したことと、10月8日に返されたことが残る`,
			returnedAt: onTime,
			want: func(before lendingRows) lendingRows {
				after := before // 貸したことは変わらない
				after.loans = []testsqlcgen.Loan{{LoanID: before.loans[0].LoanID, ItemID: rowItem, MemberID: rowMember, Status: "returned"}}
				after.returns = []testsqlcgen.ItemReturned{{LoanID: before.loans[0].LoanID, ReturnedAt: onTime}}
				return after
			},
		},
		{
			id: "4b7d03", name: "遅れて返すと、貸出停止と、その原因も残る",
			description: `Given: 蔵書Aは利用者Aに貸出中で、返却期限は10月15日である
When: 10月20日に蔵書Aを返す
Then: 利用者Aの10月27日までの貸出停止と、それがこの返却のためであることが残る`,
			returnedAt: late,
			want: func(before lendingRows) lendingRows {
				after := before
				after.loans = []testsqlcgen.Loan{{LoanID: before.loans[0].LoanID, ItemID: rowItem, MemberID: rowMember, Status: "returned"}}
				after.returns = []testsqlcgen.ItemReturned{{LoanID: before.loans[0].LoanID, ReturnedAt: late}}
				after.suspensions = []testsqlcgen.MemberSuspended{{SuspensionID: rowNew, MemberID: rowMember, SuspendedAt: late, SuspendedUntil: time.Date(2026, 10, 27, 0, 0, 0, 0, time.UTC)}}
				after.causes = []testsqlcgen.LateReturnSuspension{{LoanID: before.loans[0].LoanID, SuspensionID: rowNew}}
				return after
			},
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			manager := tx.NewPostgresManager(db.Client(), slog.New(slog.DiscardHandler))
			ctx := t.Context()
			builders.Member(ctx, t, db, memberA)
			builders.Item(ctx, t, db, itemA)
			apply := func(ctx context.Context, item item.Item) error {
				lent, err := item.Lend(event.NewItemBorrowedEvent(itemA, memberA, vo.NewLentAt(lentAt)))
				if err != nil {
					return err
				}
				return sut.ApplyLent(ctx, lent)
			}
			if !tt.returnedAt.IsZero() {
				builders.NewLentItemBuilder(memberA).WithItem(itemA).WithLentAt(lentAt).Build(ctx, t, db)
				loan := builders.CurrentLoan(ctx, t, db, itemA)
				apply = func(ctx context.Context, item item.Item) error {
					returned, err := item.Return(loan, vo.NewReturnedAt(tt.returnedAt))
					if err != nil {
						return err
					}
					return sut.ApplyReturned(ctx, returned)
				}
			}
			before, others := readLendingRows(ctx, t, db), dbassert.RowDigestsExcept(t, db.Reader, tables...)

			_, err := manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (struct{}, error) {
				item, err := sut.FindByID(ctx, itemA)
				if err != nil {
					return struct{}{}, err
				}
				return struct{}{}, apply(ctx, item)
			})

			require.NoError(t, err)
			assert.Equal(t, tt.want(before), readLendingRows(ctx, t, db))
			assert.Equal(t, others, dbassert.RowDigestsExcept(t, db.Reader, tables...))
		})
	}
}

// TestItemRepositoryApplyAfterChange は、読んだ後に別の操作が状態を変えていたら、断って何も書かないことを確かめる。
func TestItemRepositoryApplyAfterChange(t *testing.T) {
	t.Parallel()
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	lentItem := builders.NewLentItemBuilder(memberA).WithItem(itemA)
	returnedAt := vo.NewReturnedAt(time.Date(2026, 10, 8, 1, 0, 0, 0, time.UTC))
	sut := repository.NewItemRepository(idgen.NewV7())
	lend := func(ctx context.Context, read item.Item, _ vo.LoanID) error {
		lent, err := read.Lend(event.NewItemBorrowedEvent(itemA, memberA, vo.NewLentAt(time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC))))
		if err != nil {
			return err
		}
		return sut.ApplyLent(ctx, lent)
	}
	giveBack := func(ctx context.Context, read item.Item, loan vo.LoanID) error {
		returned, err := read.Return(loan, returnedAt)
		if err != nil {
			return err
		}
		return sut.ApplyReturned(ctx, returned)
	}

	tests := []struct {
		id, name, description string
		lent                  bool // Given: 蔵書Aは貸出中
		apply                 func(ctx context.Context, read item.Item, loan vo.LoanID) error
		wantErr               error
	}{
		{
			id: "4b7d05", name: "空きと読んだ後に貸し出されていたら、貸出中で断る",
			description: `Given: 蔵書Aを空きと読んだ後に、別の操作が蔵書Aを貸した
When: 読んだ蔵書Aを貸して保存する
Then: 一意索引の違反を、貸出中と答える。どの表も変わらない`,
			apply: lend, wantErr: item.ErrItemOnLoan,
		},
		{
			id: "4b7d06", name: "貸出中と読んだ後に返されていたら、先に変わったと断る",
			description: `Given: 蔵書Aを貸出中と読んだ後に、別の操作が同じ貸出を返した
When: 読んだ蔵書Aを返して保存する
Then: 終わらせる貸出が無いので、先に変わったと答える。どの表も変わらない`,
			lent: true, apply: giveBack, wantErr: item.ErrItemChanged,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			ctx, db := t.Context(), suite.NewDatabase(t)
			manager := tx.NewPostgresManager(db.Client(), slog.New(slog.DiscardHandler))
			run := func(fn func(ctx context.Context) (item.Item, error)) (item.Item, error) {
				return manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, fn)
			}
			find := func(ctx context.Context) (item.Item, error) { return sut.FindByID(ctx, itemA) }
			var loan vo.LoanID
			if tt.lent {
				lentItem.Build(ctx, t, db)
				loan = builders.CurrentLoan(ctx, t, db, itemA)
			} else {
				builders.Member(ctx, t, db, memberA)
				builders.Item(ctx, t, db, itemA)
			}
			read, err := run(find)
			require.NoError(t, err)
			if tt.lent {
				_, err = run(func(ctx context.Context) (item.Item, error) { return read, giveBack(ctx, read, loan) })
				require.NoError(t, err)
			} else {
				lentItem.Build(ctx, t, db)
			}
			before := dbassert.RowDigestsExcept(t, db.Reader)

			_, err = run(func(ctx context.Context) (item.Item, error) { return read, tt.apply(ctx, read, loan) })

			require.ErrorIs(t, err, tt.wantErr)
			assert.Equal(t, before, dbassert.RowDigestsExcept(t, db.Reader))
		})
	}
}

func TestItemRepositoryFindByID(t *testing.T) {
	t.Parallel()
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	lentItem := builders.NewLentItemBuilder(memberA).WithItem(itemA)
	sut := repository.NewItemRepository(idgen.NewV7())

	tests := []struct {
		id, name, description string
		given                 func(ctx context.Context, t *testing.T, db integrationtest.Database) item.Item // 読むはずの蔵書を返す
		wantErr               error
	}{
		{
			id: "6d3a10", name: "返した蔵書は、空きである",
			description: `Given: 蔵書Aは借りて返されている
When: 蔵書Aを読む
Then: 空きである`,
			given: func(ctx context.Context, t *testing.T, db integrationtest.Database) item.Item {
				lentItem.BuildReturned(ctx, t, db)
				return item.NewAvailable(itemA)
			},
		},
		{
			id: "6d3a13", name: "もう一度貸した蔵書は、今の貸出で貸出中である",
			description: `Given: 蔵書Aは一度返され、10月9日にもう一度貸されている
When: 蔵書Aを読む
Then: 10月9日からの貸出で貸出中である`,
			given: func(ctx context.Context, t *testing.T, db integrationtest.Database) item.Item {
				lentItem.BuildReturned(ctx, t, db)
				lentItem.WithLentAt(time.Date(2026, 10, 9, 1, 0, 0, 0, time.UTC)).Build(ctx, t, db)
				return item.NewOnLoan(itemA, builders.CurrentLoan(ctx, t, db, itemA), memberA, vo.NewDue(time.Date(2026, 10, 23, 0, 0, 0, 0, time.UTC)))
			},
		},
		{
			id: "6d3a11", name: "無い蔵書は、存在しないと返す",
			description: `Given: 蔵書Aは登録されていない
When: 蔵書Aを読む
Then: 存在しないと返す`,
			given: func(context.Context, *testing.T, integrationtest.Database) item.Item { return nil }, wantErr: errors.ErrNotFound,
		},
		{
			id: "6d3a12", name: "貸した記録の無い貸出は、内部の誤りにする",
			description: `Given: 蔵書Aの貸出中の貸出に、貸した記録が無い
When: 蔵書Aを読む
Then: 保存値の誤りとして失敗する`,
			given: func(ctx context.Context, t *testing.T, db integrationtest.Database) item.Item {
				lentItem.Build(ctx, t, db)
				_, err := db.Reader.Exec(ctx, "DELETE FROM item_lent") // 本番の書き込みでは作れない
				require.NoError(t, err)
				return nil
			},
			wantErr: errors.ErrStoredValue,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			manager := tx.NewPostgresManager(db.Client(), slog.New(slog.DiscardHandler))
			want := tt.given(t.Context(), t, db)
			got, err := manager.Run(t.Context(), tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (item.Item, error) {
				return sut.FindByID(ctx, itemA)
			})
			require.ErrorIs(t, err, tt.wantErr)
			assert.Equal(t, want, got)
		})
	}
}

func TestLendingFactsStay(t *testing.T) {
	t.Parallel()
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	tests := []struct {
		id, name, description string
		sql                   []string
	}{
		{
			id: "4b7d21", name: "起きたことは、書き換えられない",
			description: `Given: 蔵書を貸し、遅れて返した記録がある
When: アプリのロールで、貸したこと、返されたこと、貸出停止、その原因を書き換える
Then: DB が権限の不足で拒む`,
			sql: []string{
				"UPDATE item_lent SET lent_at = now()", "UPDATE item_returned SET returned_at = now()",
				"UPDATE member_suspended SET suspended_until = now()", "UPDATE late_return_suspension SET suspension_id = loan_id",
			},
		},
		{
			id: "4b7d22", name: "貸出と、起きたことは、消せない",
			description: `Given: 蔵書を貸し、遅れて返した記録がある
When: アプリのロールで、貸出か、起きたことを消す
Then: DB が権限の不足で拒む`,
			sql: []string{
				"DELETE FROM late_return_suspension", "DELETE FROM member_suspended", "DELETE FROM item_returned", "DELETE FROM item_lent", "DELETE FROM loan",
			},
		},
		{
			id: "4b7d23", name: "貸出の、蔵書と借りた人は、書き換えられない",
			description: `Given: 蔵書を貸し、遅れて返した記録がある
When: アプリのロールで、貸出の蔵書か、借りた人を書き換える
Then: DB が権限の不足で拒む`,
			sql: []string{"UPDATE loan SET item_id = item_id", "UPDATE loan SET member_id = member_id"},
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			builders.NewLentItemBuilder(memberA).WithReturnedAt(time.Date(2026, 10, 20, 1, 0, 0, 0, time.UTC)).BuildReturned(t.Context(), t, db)

			for _, sql := range tt.sql {
				_, err := db.Client().Exec(t.Context(), sql)
				require.Equal(t, "42501", rdb.SQLState(err), sql)
			}
		})
	}
}

// TestListMismatchesForTest は、競合のテストの最後に流す SQL が、食い違いを本当に見つけることを確かめる。
func TestListMismatchesForTest(t *testing.T) {
	t.Parallel()
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	tests := []struct {
		id, name, description string
		sql                   string
		want                  []string
	}{
		{
			id: "4b7d30", name: "本番の経路で書いた記録には、食い違いが無い",
			description: `Given: 蔵書を貸し、遅れて返した記録がある
When: 食い違いを調べる
Then: 0件である`,
			sql: "SELECT 1",
		},
		{
			id: "4b7d31", name: "返した貸出の状態を戻すと、見つかる",
			description: `Given: 遅れて返した貸出の状態を、貸出中に書き換えた
When: 食い違いを調べる
Then: 状態と返却の記録が合わない`,
			sql: "UPDATE loan SET status = 'on_loan'", want: []string{"状態と返却の記録が合わない"},
		},
		{
			id: "4b7d32", name: "貸した記録が無い貸出が、見つかる",
			description: `Given: 遅れて返した貸出の、貸した記録を消した
When: 食い違いを調べる
Then: 貸した記録が無く、返却は遅れたと言えない`,
			sql: "DELETE FROM item_lent", want: []string{"貸した記録が無い", "遅れた返却と貸出停止が合わない"},
		},
		{
			id: "4b7d33", name: "原因を書き忘れた貸出停止が、見つかる",
			description: `Given: 遅れて返した貸出と、貸出停止をつなぐ行を消した
When: 食い違いを調べる
Then: 遅れた返却に停止が無く、停止に原因が無い`,
			sql: "DELETE FROM late_return_suspension", want: []string{"貸出停止の原因が一つでない", "遅れた返却と貸出停止が合わない"},
		},
		{
			id: "4b7d34", name: "借りた人でない利用者の貸出停止が、見つかる",
			description: `Given: 貸出停止の利用者を、借りていない人に書き換えた
When: 食い違いを調べる
Then: 借りた人でない利用者を貸出停止にした`,
			sql:  "WITH other AS (INSERT INTO member VALUES (gen_random_uuid()) RETURNING member_id) UPDATE member_suspended SET member_id = other.member_id FROM other",
			want: []string{"借りた人でない利用者を貸出停止にした"},
		},
		{
			id: "4b7d35", name: "貸した時刻より前の返却が、見つかる",
			description: `Given: 返した時刻と停止した時刻を、貸した時刻より前に書き換えた
When: 食い違いを調べる
Then: 返した時刻が貸した時刻より前であり、返却は遅れていない`,
			sql:  "WITH moved AS (UPDATE member_suspended SET suspended_at = '2026-09-30') UPDATE item_returned SET returned_at = '2026-09-30'",
			want: []string{"返した時刻が貸した時刻より前である", "遅れた返却と貸出停止が合わない"},
		},
		{
			id: "4b7d36", name: "11冊を借りている利用者が、見つかる",
			description: `Given: 利用者Aが返していない貸出を、直接11件足した
When: 食い違いを調べる
Then: 利用者Aが、同時に10冊を超えていた`,
			sql: `WITH items AS (INSERT INTO item SELECT gen_random_uuid(), 'x' FROM generate_series(1, 11) RETURNING item_id),
loans AS (INSERT INTO loan SELECT gen_random_uuid(), item_id, (SELECT member_id FROM member), 'on_loan' FROM items RETURNING loan_id)
INSERT INTO item_lent SELECT loan_id, timestamptz '2026-11-01' + row_number() OVER () * interval '1 hour', '2026-11-15' FROM loans`,
			want: []string{"同時に10冊を超えていた"},
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			ctx := t.Context()
			builders.NewLentItemBuilder(memberA).WithReturnedAt(time.Date(2026, 10, 20, 1, 0, 0, 0, time.UTC)).BuildReturned(ctx, t, db)
			_, err := db.Reader.Exec(ctx, tt.sql) // アプリのロールでは書けない
			require.NoError(t, err)

			rows, err := testsqlcgen.New(db.Reader).ListMismatchesForTest(ctx)

			require.NoError(t, err)
			var got []string
			for _, row := range rows {
				got = append(got, row.Mismatch)
			}
			assert.ElementsMatch(t, tt.want, got)
		})
	}
}
