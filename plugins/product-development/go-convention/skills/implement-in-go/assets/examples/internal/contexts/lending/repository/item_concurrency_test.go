package repository_test

// BDD の資料: docs/lending/問題設定.md

import (
	"context"
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// changeTogether は、二つの操作に同じ状態の蔵書を読ませ、先の操作がコミットしてから、後の操作に保存させる。between があれば、その間に行う。
func changeTogether(t *testing.T, db integrationtest.Database, id sharedvo.ItemID, change func(ctx context.Context, i int, item item.Item) error, between func(context.Context, *testing.T, integrationtest.Database)) (first, second error) {
	t.Helper()
	ctx, s := integrationtest.NewScenario(t)
	items := repository.NewItemRepository(idgen.NewV7())
	manager := tx.NewPostgresManager(db.Client(), slog.New(slog.DiscardHandler))
	gates := [2]*integrationtest.Turn{integrationtest.NewTurn(), integrationtest.NewTurn()}
	var workers [2]<-chan integrationtest.Reply[struct{}]
	for i := range workers {
		workers[i] = integrationtest.Launch(ctx, s, func(ctx context.Context) (struct{}, error) {
			return manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (struct{}, error) {
				item, err := items.FindByID(ctx, id)
				if err != nil {
					return struct{}{}, err
				}
				if err := gates[i].Pause(ctx); err != nil {
					return struct{}{}, err
				}
				return struct{}{}, change(ctx, i, item)
			})
		})
	}
	for _, gate := range gates {
		integrationtest.Receive(t, ctx, "蔵書を読んだ", gate.Arrived)
	}
	close(gates[0].Proceed)
	first = integrationtest.Receive(t, ctx, "先の操作の応答", workers[0]).Err
	if between != nil {
		between(ctx, t, db)
	}
	close(gates[1].Proceed)
	return first, integrationtest.Receive(t, ctx, "後の操作の応答", workers[1]).Err
}

func TestItemRepositoryConcurrentChange(t *testing.T) {
	t.Parallel()
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	memberB := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f12"))
	items := repository.NewItemRepository(idgen.NewV7())
	lend := func(ctx context.Context, i int, item item.Item, _ vo.LoanID) error {
		member := [2]sharedvo.MemberID{memberA, memberB}[i]
		lent, err := item.Lend(event.NewItemBorrowedEvent(itemA, member, vo.NewLentAt(time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC))))
		if err != nil {
			return err
		}
		return items.ApplyLent(ctx, lent)
	}
	giveBack := func(ctx context.Context, _ int, item item.Item, loan vo.LoanID) error {
		returned, err := item.Return(loan, vo.NewReturnedAt(time.Date(2026, 10, 8, 1, 0, 0, 0, time.UTC)))
		if err != nil {
			return err
		}
		return items.ApplyReturned(ctx, returned)
	}

	tests := []struct {
		id, name, description string
		given                 func(ctx context.Context, t *testing.T, db integrationtest.Database)
		change                func(ctx context.Context, i int, item item.Item, loan vo.LoanID) error
		between               func(ctx context.Context, t *testing.T, db integrationtest.Database) // 先の操作がコミットしてから、後の操作が保存するまでに起きること
		wantErr               error                                                                // 後の操作の答え
		wantLoans             int                                                                  // 貸した事実の件数
		wantReturns           int                                                                  // 返した事実の件数。貸出の状態とも一致する
		wantHolder            *sharedvo.MemberID                                                   // 蔵書Aを借りている利用者
	}{
		{
			id: "BDD-LENDING-012", name: "二人が同じ蔵書を同時に借りても、貸すのは一人だけである",
			description: `Given: 蔵書Aは空き
When: 利用者Aと利用者Bが、同時に蔵書Aを借りる
Then: 一方だけが成立し、もう一方は貸出中で断る`,
			given: func(ctx context.Context, t *testing.T, db integrationtest.Database) {
				builders.Item(ctx, t, db, itemA)
				builders.Member(ctx, t, db, memberA)
				builders.Member(ctx, t, db, memberB)
			},
			change: lend, wantErr: item.ErrItemOnLoan, wantLoans: 1, wantHolder: &memberA,
		},
		{
			id: "BDD-LENDING-013", name: "返却が重なっても、次の人の貸出は終わらない",
			description: `Given: 二台の貸出機が、利用者Aに貸出中の蔵書Aを返そうとしている
And: 一台目が返却を終え、続けて利用者Bが蔵書Aを借りた
When: 二台目が、利用者Aの貸出を見たまま返却を確定しようとする
Then: 二台目の返却は成立せず、蔵書Aは利用者Bに貸出中のままである`,
			given:   builders.NewLentItemBuilder(memberA).WithItem(itemA).Build,
			change:  giveBack,
			between: builders.NewLentItemBuilder(memberB).WithItem(itemA).WithLentAt(time.Date(2026, 10, 8, 1, 1, 0, 0, time.UTC)).Build,
			wantErr: item.ErrItemChanged, wantLoans: 2, wantReturns: 1, wantHolder: &memberB,
		},
		{
			id: "4b7d10", name: "同じ貸出の返却が重なったら、返した事実は一件だけ残る",
			description: `Given: 蔵書Aは利用者Aに貸出中
When: 二つの操作が、同じ貸出を見てから、順に返却を確定する
Then: 後の返却は成立せず、返した事実は一件である`,
			given: builders.NewLentItemBuilder(memberA).WithItem(itemA).Build, change: giveBack,
			wantErr: item.ErrItemChanged, wantLoans: 1, wantReturns: 1,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			tt.given(t.Context(), t, db)
			var loan vo.LoanID
			if tt.wantReturns > 0 {
				loan = builders.CurrentLoan(t.Context(), t, db, itemA)
			}

			first, second := changeTogether(t, db, itemA, func(ctx context.Context, i int, item item.Item) error {
				return tt.change(ctx, i, item, loan)
			}, tt.between)

			require.NoError(t, first)
			require.ErrorIs(t, second, tt.wantErr)
			rows := readLendingRows(t.Context(), t, db)
			require.Len(t, rows.loans, tt.wantLoans, "断られた操作の貸出は残らない")
			require.Len(t, rows.lents, tt.wantLoans)
			require.Len(t, rows.returns, tt.wantReturns)
			var holders []uuid.UUID
			for _, row := range rows.loans {
				if row.Status == "on_loan" {
					holders = append(holders, row.MemberID.Bytes)
				}
			}
			require.Len(t, holders, tt.wantLoans-tt.wantReturns)
			builders.RequireConsistent(t.Context(), t, db)
			if tt.wantHolder != nil {
				require.Equal(t, tt.wantHolder.Value(), holders[0])
			}
		})
	}
}
