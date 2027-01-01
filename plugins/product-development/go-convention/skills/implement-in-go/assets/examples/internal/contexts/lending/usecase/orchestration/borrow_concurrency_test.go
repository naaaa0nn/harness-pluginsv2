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
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// observedBorrowers は、接続の PID を知らせてから借り手を読み、held があれば読んだ直後に止まる。
type observedBorrowers struct {
	borrower.Repository
	pid  chan<- int32
	held *integrationtest.Turn
}

func (r observedBorrowers) FindByID(ctx context.Context, id sharedvo.MemberID) (borrower.Borrower, error) {
	pid, err := integrationtest.BackendPID(ctx)
	if err != nil {
		return borrower.Borrower{}, err
	}
	select {
	case r.pid <- pid:
	default: // 初回の接続だけを観測する
	}
	found, err := r.Repository.FindByID(ctx, id)
	if err != nil || r.held == nil {
		return found, err
	}
	return found, r.held.Pause(ctx)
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
			db := suite.NewDatabase(t)
			clock := &movingClock{time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)}
			pool := db.Client()
			require.GreaterOrEqual(t, pool.Config().MaxConns, int32(3)) // 二つの操作用と観測用の接続を確保する
			ctx, s := integrationtest.NewScenario(t)
			observer, err := db.Reader.Acquire(ctx)
			require.NoError(t, err)
			t.Cleanup(observer.Release)

			memberA := sharedvo.NewMemberIDFromUUID(uuid.New())
			for range 9 {
				builders.NewLentItemBuilder(memberA).Build(ctx, t, db)
			}
			items := [2]sharedvo.ItemID{sharedvo.NewItemIDFromUUID(uuid.New()), sharedvo.NewItemIDFromUUID(uuid.New())}
			pids := [2]chan int32{make(chan int32, 1), make(chan int32, 1)}
			held := integrationtest.NewTurn()
			borrow := func(i int, held *integrationtest.Turn) <-chan integrationtest.Reply[struct{}] {
				builders.Item(ctx, t, db, items[i])
				sut := orchestration.NewBorrowItemUsecase(
					tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler)),
					observedBorrowers{repository.NewBorrowerRepository(), pids[i], held},
					repository.NewItemRepository(idgen.NewV7()), clock,
				)
				return integrationtest.Launch(ctx, s, func(ctx context.Context) (struct{}, error) {
					return struct{}{}, sut.Execute(ctx, orchestration.BorrowItemInput{Member: memberA, Item: items[i]})
				})
			}

			first := borrow(0, held)
			integrationtest.Receive(t, ctx, "先の操作が借り手を読んだ", held.Arrived)
			second := borrow(1, nil)
			integrationtest.WaitBlocked(t, ctx, observer,
				integrationtest.Receive(t, ctx, "待つ側の PID", pids[1]), integrationtest.Receive(t, ctx, "ロックを持つ側の PID", pids[0]), second)
			clock.now = clock.now.AddDate(0, 0, 1) // 借り手を読んだ後に日が変わる
			close(held.Proceed)

			require.NoError(t, integrationtest.Receive(t, ctx, "先の操作の応答", first).Err)
			rejected := integrationtest.Receive(t, ctx, "後の操作の応答", second)
			var count, rejectedLoans int
			require.NoError(t, observer.QueryRow(ctx, "SELECT count(*) FROM loan WHERE member_id=$1", memberA.Value().String()).Scan(&count))
			require.NoError(t, observer.QueryRow(ctx, "SELECT count(*) FROM loan WHERE item_id=$1", items[1].Value().String()).Scan(&rejectedLoans))
			require.Equal(t, 10, count, "確定した冊数")
			require.ErrorIs(t, rejected.Err, tt.wantErr)
			require.Zero(t, rejectedLoans, "断られた貸出は残らない")
			var due time.Time
			require.NoError(t, observer.QueryRow(ctx, "SELECT due_on FROM item_lent JOIN loan USING (loan_id) WHERE item_id=$1", items[0].Value().String()).Scan(&due))
			require.Equal(t, "2026-10-16", due.Format(time.DateOnly), "借りられるかを判断した日から数える")
			builders.RequireConsistent(ctx, t, db)
		})
	}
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
			db := suite.NewDatabase(t)
			now := fixedClock{time.Date(2026, 10, tt.day, 1, 0, 0, 0, time.UTC)}
			ctx, s := integrationtest.NewScenario(t)
			observer, err := db.Reader.Acquire(ctx)
			require.NoError(t, err)
			t.Cleanup(observer.Release)
			memberA := sharedvo.NewMemberIDFromUUID(uuid.New())
			itemA, itemB := sharedvo.NewItemIDFromUUID(uuid.New()), sharedvo.NewItemIDFromUUID(uuid.New())
			builders.NewLentItemBuilder(memberA).WithItem(itemA).Build(ctx, t, db) // 返却期限は10月15日
			for range tt.lent - 1 {
				builders.NewLentItemBuilder(memberA).Build(ctx, t, db)
			}
			builders.Item(ctx, t, db, itemB)
			loanA := builders.CurrentLoan(ctx, t, db, itemA)

			manager := tx.NewPostgresManager(db.Client(), slog.New(slog.DiscardHandler))
			items := repository.NewItemRepository(idgen.NewV7())
			held := integrationtest.NewTurn() // 借り手をロックして読んだ操作を、ここで止める
			borrow := func(pid chan<- int32, held *integrationtest.Turn) <-chan integrationtest.Reply[struct{}] {
				sut := orchestration.NewBorrowItemUsecase(manager, observedBorrowers{repository.NewBorrowerRepository(), pid, held}, items, now)
				return integrationtest.Launch(ctx, s, func(ctx context.Context) (struct{}, error) {
					return struct{}{}, sut.Execute(ctx, orchestration.BorrowItemInput{Member: memberA, Item: itemB})
				})
			}
			holder, waiter := make(chan int32, 1), make(chan int32, 1)
			borrowed := borrow(holder, held)
			integrationtest.Receive(t, ctx, "借り手を読んだ", held.Arrived)
			if tt.waits {
				borrowed = borrow(waiter, nil)
				integrationtest.WaitBlocked(t, ctx, observer,
					integrationtest.Receive(t, ctx, "待つ側の PID", waiter), integrationtest.Receive(t, ctx, "ロックを持つ側の PID", holder), borrowed)
			}

			// 返却は借り手のロックを待たないので、借りる操作が止まっていても終わる。
			require.NoError(t, command.NewReturnItemUsecase(manager, items, now).Execute(ctx, command.ReturnItemInput{Item: itemA, Loan: loanA}))
			close(held.Proceed)

			require.ErrorIs(t, integrationtest.Receive(t, ctx, "借りる操作の応答", borrowed).Err, tt.wantErr)
			want := tt.lent - 1 // 蔵書Aは返された
			if tt.wantErr == nil {
				want++
			}
			var onLoan int
			require.NoError(t, observer.QueryRow(ctx, "SELECT count(*) FROM loan WHERE status = 'on_loan'").Scan(&onLoan))
			require.Equal(t, want, onLoan)
			builders.RequireConsistent(ctx, t, db)
		})
	}
}
