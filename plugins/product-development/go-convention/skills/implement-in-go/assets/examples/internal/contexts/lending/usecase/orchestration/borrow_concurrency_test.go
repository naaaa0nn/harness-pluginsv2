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
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			clock := &movingClock{time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)}
			pool := suite.Database.Client()
			require.GreaterOrEqual(t, pool.Config().MaxConns, int32(3)) // 二つの操作用と観測用の接続を確保する
			ctx, s := integrationtest.NewScenario(t)
			observer, err := suite.Reader.Acquire(ctx)
			require.NoError(t, err)
			t.Cleanup(observer.Release)

			memberA := sharedvo.NewMemberIDFromUUID(uuid.New())
			for range 9 {
				builders.NewLentItemBuilder(memberA).Build(ctx, t)
			}
			items := [2]sharedvo.ItemID{sharedvo.NewItemIDFromUUID(uuid.New()), sharedvo.NewItemIDFromUUID(uuid.New())}
			pids := [2]chan int32{make(chan int32, 1), make(chan int32, 1)}
			held := integrationtest.NewTurn()
			borrow := func(i int, held *integrationtest.Turn) <-chan integrationtest.Reply[struct{}] {
				builders.Item(ctx, t, items[i])
				sut := orchestration.NewBorrowItemUsecase(
					tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler)),
					observedBorrowers{repository.NewBorrowerRepository(), pids[i], held},
					repository.NewItemRepository(slog.New(slog.DiscardHandler)), clock,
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
			clock.now = clock.now.AddDate(0, 0, 1) // 処理している間に日が変わっても、返却期限は変わらない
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
			require.NoError(t, observer.QueryRow(ctx, "SELECT due_on FROM loan WHERE item_id=$1", items[0].Value().String()).Scan(&due))
			require.Equal(t, "2026-10-15", due.Format(time.DateOnly), "借りる操作を始めた日から数える")
		})
	}
}

func TestBorrowItemRefusesOverdueBorrowerWhenReturnedTogether(t *testing.T) {
	tests := []struct {
		id, name, description string
		waits                 bool          // 借りる操作が、借り手のロックを待っている間に返すか
		later                 time.Duration // 返す操作を、借りる操作よりどれだけ後に始めるか
		wantErr               error         // 借りる操作の答え
	}{
		{
			id: "BDD-LENDING-026", name: "延滞の返却と貸出が重なっても、延滞した人には貸さない",
			description: `Given: 利用者Aは蔵書Aを延滞していて、蔵書Bは空き
When: 利用者Aが蔵書Bを借りる操作の間に、蔵書Aの返却が確定する
Then: 蔵書Aは空きになり、利用者Aが蔵書Bを借りることは断る`,
			wantErr: borrower.ErrOverdue,
		},
		{
			id: "b6e2c1", name: "借り手を読む前に延滞の返却が確定したら、罰則期間で断る",
			description: `Given: 利用者Aは蔵書Aを延滞していて、蔵書Bは空き
And: 利用者Aが蔵書Bを借りる操作は、同じ利用者の別の操作が終わるのを待っている
When: 待つ間に、蔵書Aの返却が確定する
Then: 蔵書Aは空きになり、利用者Aが蔵書Bを借りることは断る`,
			waits: true, wantErr: borrower.ErrPenaltyPeriod,
		},
		{
			id: "b6e2c2", name: "借り手を読む前に、後から始めた返却が確定したら、先に変わったと断る",
			description: `Given: 利用者Aは蔵書Aを延滞していて、蔵書Bは空き
And: 利用者Aが蔵書Bを借りる操作は、同じ利用者の別の操作が終わるのを待っている
When: 待つ間に、1分後に始めた蔵書Aの返却が確定する
Then: 蔵書Aは空きになり、利用者Aが蔵書Bを借りることは断る`,
			waits: true, later: time.Minute, wantErr: borrower.ErrBorrowerChanged,
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			now := fixedClock{time.Date(2026, 10, 20, 1, 0, 0, 0, time.UTC)}
			ctx, s := integrationtest.NewScenario(t)
			observer, err := suite.Reader.Acquire(ctx)
			require.NoError(t, err)
			t.Cleanup(observer.Release)
			memberA := sharedvo.NewMemberIDFromUUID(uuid.New())
			itemA, itemB := sharedvo.NewItemIDFromUUID(uuid.New()), sharedvo.NewItemIDFromUUID(uuid.New())
			builders.NewLentItemBuilder(memberA).WithItem(itemA).Build(ctx, t) // 返却期限は10月15日
			builders.Item(ctx, t, itemB)

			manager := tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler))
			items := repository.NewItemRepository(slog.New(slog.DiscardHandler))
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

			// 返却は借り手をロックしないので、借りる操作が止まっていても終わる。
			require.NoError(t, command.NewReturnItemUsecase(manager, items, fixedClock{now.now.Add(tt.later)}).Execute(ctx, itemA))
			close(held.Proceed)

			require.ErrorIs(t, integrationtest.Receive(t, ctx, "借りる操作の応答", borrowed).Err, tt.wantErr)
			var open int
			require.NoError(t, observer.QueryRow(ctx, "SELECT count(*) FROM loan l WHERE NOT EXISTS (SELECT 1 FROM loan_return r WHERE (r.item_id, r.loan_no) = (l.item_id, l.loan_no))").Scan(&open))
			require.Zero(t, open, "蔵書Aは返され、蔵書Bは貸していない")
		})
	}
}
