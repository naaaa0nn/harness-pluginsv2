package orchestration_test

// BDD の資料: docs/lending/問題設定.md

import (
	"context"
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/borrower"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/contexts/lending/usecase/command"
	"example.com/library/internal/contexts/lending/usecase/orchestration"
	"example.com/library/internal/crosscutting/clock"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/integrationtest/interleave"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// readsItem は、蔵書を読む SQL である。借りる操作は、借り手をロックして読んだ後に送る。
const readsItem = "FROM item i"

// borrowing は、本番と同じ組み立てで、member が itemID を借りる操作を作る。
func borrowing(race *interleave.Race, now clock.Clock, member sharedvo.MemberID, itemID sharedvo.ItemID) interleave.Operation {
	sut := orchestration.NewBorrowItemUsecase(tx.NewPostgresManager(race.Pool(), slog.New(slog.DiscardHandler)),
		repository.NewBorrowerRepository(), repository.NewItemRepository(idgen.NewV7()), now)
	return func(ctx context.Context) error {
		return sut.Execute(ctx, orchestration.BorrowItemInput{Member: member, Item: itemID})
	}
}

// returning は、本番と同じ組み立てで、いまの貸出を返す操作を作る。
func returning(ctx context.Context, t *testing.T, db integrationtest.Database, race *interleave.Race, now clock.Clock, itemID sharedvo.ItemID) interleave.Operation {
	t.Helper()
	sut := command.NewReturnItemUsecase(tx.NewPostgresManager(race.Pool(), slog.New(slog.DiscardHandler)), repository.NewItemRepository(idgen.NewV7()), now)
	input := command.ReturnItemInput{Item: itemID, Loan: builders.CurrentLoan(ctx, t, db, itemID)}
	return func(ctx context.Context) error { return sut.Execute(ctx, input) }
}

// nineLoans は、9冊借りている利用者と、空きの蔵書二つを作る。
func nineLoans(ctx context.Context, t *testing.T, db integrationtest.Database) (sharedvo.MemberID, [2]sharedvo.ItemID) {
	t.Helper()
	member := sharedvo.NewMemberIDFromUUID(uuid.New())
	for range 9 {
		builders.NewLentItemBuilder(member).Build(ctx, t, db)
	}
	items := [2]sharedvo.ItemID{sharedvo.NewItemIDFromUUID(uuid.New()), sharedvo.NewItemIDFromUUID(uuid.New())}
	for _, id := range items {
		builders.Item(ctx, t, db, id)
	}
	return member, items
}

func TestBorrowItemKeepsLimitWhenConcurrent(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		wantErr               error // 後の操作の答え
	}{
		{
			id: "BDD-LENDING-011", name: "同じ利用者が二台の貸出機で同時に借りても、10冊を超えない",
			description: `Given: 利用者Aは9冊借りている
And: 蔵書Aと蔵書Bは空き
When: 利用者Aが、二台の貸出機で、蔵書Aと蔵書Bを同時に借りる
Then: 一方だけが成立して10冊になり、もう一方は上限で断る`,
			wantErr: borrower.ErrLoanLimit,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			ctx, db := t.Context(), suite.NewDatabase(t)
			now := &movingClock{time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)}
			member, items := nineLoans(ctx, t, db)
			race := interleave.New(t, db)

			first := race.Start(borrowing(race, now, member, items[0]))
			first.StopBefore(readsItem)
			second := race.Start(borrowing(race, now, member, items[1]))
			second.WaitsFor(first)
			now.now = now.now.AddDate(0, 0, 1) // 借り手を読んだ後に日が変わる

			require.NoError(t, first.Finish())
			require.ErrorIs(t, second.Finish(), tt.wantErr)
			var count, rejected int
			require.NoError(t, db.Reader.QueryRow(ctx, "SELECT count(*), count(*) FILTER (WHERE item_id=$2) FROM loan WHERE member_id=$1", member.Value().String(), items[1].Value().String()).Scan(&count, &rejected))
			require.Equal(t, 10, count, "確定した冊数")
			require.Zero(t, rejected, "断られた貸出は残らない")
			var due time.Time
			require.NoError(t, db.Reader.QueryRow(ctx, "SELECT due_on FROM item_lent JOIN loan USING (loan_id) WHERE item_id=$1", items[0].Value().String()).Scan(&due))
			require.Equal(t, "2026-10-16", due.Format(time.DateOnly), "借りられるかを判断した日から数える")
			builders.RequireConsistent(ctx, t, db)
		})
	}
}

// TestBorrowItemInAnyOrder は、止める所を決めずに、SQL の前での切り替えが二回以下の順を、すべて試す。
func TestBorrowItemInAnyOrder(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		waits                 bool // ロックを待つ順があるか
		round                 func(t *testing.T, order *interleave.Order)
	}{
		{
			id: "b6e2e1", name: "同じ利用者が二冊を借りる操作がどう重なっても、10冊を超えない",
			description: `Given: 利用者Aは9冊借りていて、蔵書Aと蔵書Bは空き
When: 利用者Aが、蔵書Aと蔵書Bを同時に借りる
Then: 一冊ずつ順に借りた時と同じく、一方だけが成立し、もう一方は上限で断る`,
			waits: true, round: borrowTwoInOrder,
		},
		{
			id: "b6e2e2", name: "延滞の返却がどの SQL の間で確定しても、延滞した人には貸さない",
			description: `Given: 利用者Aは蔵書Aを延滞していて、蔵書Bは空き
When: 利用者Aが蔵書Bを借りる操作と、蔵書Aを返す操作が重なる
Then: 返却は成立し、借りる操作は延滞か貸出停止で断る`,
			round: borrowWhileReturningInOrder,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got := interleave.Explore(t, 2, tt.round)
			require.Equal(t, tt.waits, got.Waited > 0, "ロックを待つ順があるか")
		})
	}
}

func borrowTwoInOrder(t *testing.T, order *interleave.Order) {
	t.Helper()
	ctx, db := t.Context(), suite.NewDatabase(t)
	now := fixedClock{time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)}
	member, items := nineLoans(ctx, t, db)
	race := interleave.New(t, db)

	answers := race.Follow(order, borrowing(race, now, member, items[0]), borrowing(race, now, member, items[1]))

	winner := 0
	if answers[0] != nil {
		winner = 1
	}
	require.NoError(t, answers[winner])
	require.ErrorIs(t, answers[1-winner], borrower.ErrLoanLimit)
	var won, lost int
	require.NoError(t, db.Reader.QueryRow(ctx, "SELECT count(*) FILTER (WHERE item_id=$1), count(*) FILTER (WHERE item_id=$2) FROM loan", items[winner].Value().String(), items[1-winner].Value().String()).Scan(&won, &lost))
	require.Equal(t, [2]int{1, 0}, [2]int{won, lost}, "成立した側の貸出だけが残る")
	builders.RequireConsistent(ctx, t, db)
}

// borrowWhileReturningInOrder は、借り手を読む SQL を二つに分けると、その間に返却が確定する順も試す。
func borrowWhileReturningInOrder(t *testing.T, order *interleave.Order) {
	t.Helper()
	ctx, db := t.Context(), suite.NewDatabase(t)
	now := fixedClock{time.Date(2026, 10, 20, 1, 0, 0, 0, time.UTC)} // 返却期限の10月15日を過ぎている
	member := sharedvo.NewMemberIDFromUUID(uuid.New())
	overdue, free := sharedvo.NewItemIDFromUUID(uuid.New()), sharedvo.NewItemIDFromUUID(uuid.New())
	builders.NewLentItemBuilder(member).WithItem(overdue).Build(ctx, t, db)
	builders.Item(ctx, t, db, free)
	race := interleave.New(t, db)

	answers := race.Follow(order, borrowing(race, now, member, free), returning(ctx, t, db, race, now, overdue))

	require.True(t, errors.Is(answers[0], borrower.ErrOverdue) || errors.Is(answers[0], borrower.ErrSuspended), "借りる操作の答え: %v", answers[0])
	require.NoError(t, answers[1])
	builders.RequireConsistent(ctx, t, db)
}

func TestBorrowItemWhenReturnedTogether(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		lent                  int   // Given: 利用者Aが10月1日に借りた冊数。蔵書Aを含む
		day                   int   // 借りる操作と返す操作をする、10月の日
		waits                 bool  // 借りる操作が、借り手のロックを待っている間に返すか
		wantErr               error // 借りる操作の答え
	}{
		{
			id: "BDD-LENDING-026", name: "延滞の返却と貸出が重なっても、延滞した人には貸さない",
			description: `Given: 利用者Aは蔵書Aを延滞していて、蔵書Bは空き
When: 利用者Aが蔵書Bを借りる操作の間に、蔵書Aの返却が確定する
Then: 蔵書Aは空きになり、利用者Aが蔵書Bを借りることは断る`,
			lent: 1, day: 20, wantErr: borrower.ErrOverdue,
		},
		{
			id: "b6e2c1", name: "借り手を読む前に延滞の返却が確定したら、貸出停止で断る",
			description: `Given: 利用者Aは蔵書Aを延滞していて、蔵書Bは空き
And: 利用者Aが蔵書Bを借りる操作は、同じ利用者の別の操作が終わるのを待っている
When: 待つ間に、蔵書Aの返却が確定する
Then: 蔵書Aは空きになり、利用者Aが蔵書Bを借りることは断る`,
			lent: 1, day: 20, waits: true, wantErr: borrower.ErrSuspended,
		},
		{
			id: "b6e2c3", name: "借り手を読んだ後に一冊返されても、読んだ時の冊数で断る",
			description: `Given: 利用者Aは蔵書Aを含む10冊を借りていて、蔵書Bは空き
When: 利用者Aが蔵書Bを借りる操作が借り手を読んだ後に、蔵書Aの返却が確定する
Then: 蔵書Aは空きになり、利用者Aが蔵書Bを借りることは上限で断る`,
			lent: 10, day: 8, wantErr: borrower.ErrLoanLimit,
		},
		{
			id: "BDD-LENDING-028", name: "借りる要求が待つ間に一冊返されたら、空いた枠で借りられる",
			description: `Given: 利用者Aは蔵書Aを含む10冊を借りていて、蔵書Bは空き
And: 利用者Aが蔵書Bを借りる要求を送り、その処理が進む前に、別の貸出機で蔵書Aが返された
When: 蔵書Bを借りる要求を処理する
Then: 借りられて、利用者Aは10冊借りている`,
			lent: 10, day: 8, waits: true,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			ctx, db := t.Context(), suite.NewDatabase(t)
			now := fixedClock{time.Date(2026, 10, tt.day, 1, 0, 0, 0, time.UTC)}
			memberA := sharedvo.NewMemberIDFromUUID(uuid.New())
			itemA, itemB := sharedvo.NewItemIDFromUUID(uuid.New()), sharedvo.NewItemIDFromUUID(uuid.New())
			builders.NewLentItemBuilder(memberA).WithItem(itemA).Build(ctx, t, db) // 返却期限は10月15日
			for range tt.lent - 1 {
				builders.NewLentItemBuilder(memberA).Build(ctx, t, db)
			}
			builders.Item(ctx, t, db, itemB)
			race := interleave.New(t, db)

			reading := race.Start(borrowing(race, now, memberA, itemB)) // 借り手をロックして読んだ後で止める
			reading.StopBefore(readsItem)
			borrowed := reading
			if tt.waits {
				borrowed = race.Start(borrowing(race, now, memberA, itemB))
				borrowed.WaitsFor(reading)
			}
			// 返却は借り手のロックを待たないので、借りる操作が止まっていても終わる。
			require.NoError(t, race.Start(returning(ctx, t, db, race, now, itemA)).Finish())
			if tt.waits {
				require.Error(t, reading.Finish(), "返却の前に借り手を読んだ操作は断る")
			}

			require.ErrorIs(t, borrowed.Finish(), tt.wantErr)
			want := tt.lent - 1 // 蔵書Aは返された
			if tt.wantErr == nil {
				want++
			}
			var onLoan int
			require.NoError(t, db.Reader.QueryRow(ctx, "SELECT count(*) FROM loan WHERE status = 'on_loan'").Scan(&onLoan))
			require.Equal(t, want, onLoan)
			builders.RequireConsistent(ctx, t, db)
		})
	}
}
