package orchestration_test

// BDD の資料: docs/lending/問題設定.md

import (
	"context"
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/require"

	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/domain/member"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/contexts/lending/usecase/orchestration"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// observedMembers は、接続の PID を知らせてから利用者を読み、held があれば読んだ直後に止まる。
type observedMembers struct {
	member.Repository
	pid  chan<- int32
	held *integrationtest.Turn
}

func (r observedMembers) FindByID(ctx context.Context, id sharedvo.MemberID) (member.Member, error) {
	pid, err := integrationtest.BackendPID(ctx)
	if err != nil {
		return member.Member{}, err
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
			wantErr: member.ErrLoanLimit,
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			now := time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)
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
					observedMembers{repository.NewMemberRepository(), pids[i], held},
					repository.NewItemRepository(fixedClock{now}), fixedID{uuid.New()},
				)
				return integrationtest.Launch(ctx, s, func(ctx context.Context) (struct{}, error) {
					return struct{}{}, sut.Execute(ctx, orchestration.BorrowItemInput{Member: memberA, Item: items[i], LentAt: itemvo.NewLentAt(now)})
				})
			}

			first := borrow(0, held)
			integrationtest.Receive(t, ctx, "先の操作が冊数を読んだ", held.Arrived)
			second := borrow(1, nil)
			integrationtest.WaitBlocked(t, ctx, observer,
				integrationtest.Receive(t, ctx, "待つ側の PID", pids[1]), integrationtest.Receive(t, ctx, "ロックを持つ側の PID", pids[0]), second)
			close(held.Proceed)

			require.NoError(t, integrationtest.Receive(t, ctx, "先の操作の応答", first).Err)
			rejected := integrationtest.Receive(t, ctx, "後の操作の応答", second)
			var count, rejectedLoans int
			require.NoError(t, observer.QueryRow(ctx, "SELECT count(*) FROM active_loan WHERE member_id=$1", memberA.Value().String()).Scan(&count))
			require.NoError(t, observer.QueryRow(ctx, "SELECT count(*) FROM loan WHERE item_id=$1", items[1].Value().String()).Scan(&rejectedLoans))
			require.Equal(t, 10, count, "確定した冊数")
			require.ErrorIs(t, rejected.Err, tt.wantErr)
			require.Zero(t, rejectedLoans, "断られた貸出の事実も残らない")
		})
	}
}
