package orchestration_test

import (
	"context"
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/borrower"
	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/contexts/lending/usecase/command"
	"example.com/library/internal/contexts/lending/usecase/orchestration"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/integrationtest/dbassert"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// observedItems は、始めた接続の PID を知らせ、書いた後、コミットの前に written を呼ぶ。
type observedItems struct {
	item.Repository
	pid     chan<- int32
	written func(ctx context.Context) error
}

func (r observedItems) FindByID(ctx context.Context, id sharedvo.ItemID) (item.Item, error) {
	pid, err := integrationtest.BackendPID(ctx)
	if err != nil {
		return nil, err
	}
	r.pid <- pid // 一つの操作で一度だけ読む。やり直すと、ここで止まって時間切れになる
	return r.Repository.FindByID(ctx, id)
}

func (r observedItems) ApplyLent(ctx context.Context, evt event.ItemLentEvent) error {
	if err := r.Repository.ApplyLent(ctx, evt); err != nil {
		return err
	}
	return r.written(ctx)
}

func (r observedItems) ApplyReturned(ctx context.Context, evt event.ItemReturnedEvent) error {
	if err := r.Repository.ApplyReturned(ctx, evt); err != nil {
		return err
	}
	return r.written(ctx)
}

// operation は、書く操作の一つである。member があれば借り、無ければ返す。
type operation struct{ member, item string }

// overlap は、利用者AとB、蔵書XとYを使う場面である。
type overlap struct {
	members map[string]sharedvo.MemberID
	items   map[string]sharedvo.ItemID
	manager *tx.Manager
	now     fixedClock
}

// newOverlap は、lent の蔵書を、10月1日から利用者Aに貸している場面を作る。
func newOverlap(ctx context.Context, t *testing.T, db integrationtest.Database, lent ...string) overlap {
	t.Helper()
	o := overlap{
		members: map[string]sharedvo.MemberID{"A": sharedvo.NewMemberIDFromUUID(uuid.New()), "B": sharedvo.NewMemberIDFromUUID(uuid.New())},
		items:   map[string]sharedvo.ItemID{"X": sharedvo.NewItemIDFromUUID(uuid.New()), "Y": sharedvo.NewItemIDFromUUID(uuid.New())},
		manager: tx.NewPostgresManager(db.Client(), slog.New(slog.DiscardHandler)),
		now:     fixedClock{time.Date(2026, 10, 20, 1, 0, 0, 0, time.UTC)}, // 返却期限の10月15日を過ぎている
	}
	for _, id := range o.members {
		builders.Member(ctx, t, db, id)
	}
	for _, id := range o.items {
		builders.Item(ctx, t, db, id)
	}
	for _, name := range lent {
		builders.NewLentItemBuilder(o.members["A"]).WithItem(o.items[name]).Build(ctx, t, db)
	}
	return o
}

// prepare は、操作を組み立てる。返す操作が指す貸出は、ここで読む。
func (o overlap) prepare(ctx context.Context, t *testing.T, db integrationtest.Database, op operation, pid chan<- int32, written func(context.Context) error) func(context.Context) (struct{}, error) {
	t.Helper()
	items := observedItems{repository.NewItemRepository(idgen.NewV7()), pid, written}
	if op.member == "" {
		input := command.ReturnItemInput{Item: o.items[op.item], Loan: builders.CurrentLoan(ctx, t, db, o.items[op.item])}
		return func(ctx context.Context) (struct{}, error) {
			return struct{}{}, command.NewReturnItemUsecase(o.manager, items, o.now).Execute(ctx, input)
		}
	}
	// 借りる操作は、借り手のロックを待つ前の PID を知らせる。
	borrowers := observedBorrowers{repository.NewBorrowerRepository(), pid, nil}
	items.pid = make(chan int32, 1)
	return func(ctx context.Context) (struct{}, error) {
		return struct{}{}, orchestration.NewBorrowItemUsecase(o.manager, borrowers, items, o.now).
			Execute(ctx, orchestration.BorrowItemInput{Member: o.members[op.member], Item: o.items[op.item]})
	}
}

func written(context.Context) error { return nil }

// TestWritesOverlap は、先の操作が書いてからコミットするまでの間に、後の操作を始める。
func TestWritesOverlap(t *testing.T) {
	t.Parallel()
	undone := errors.Define(errors.ErrInternal, "undone_for_test", "先の操作を取り消す")
	tests := []struct {
		id, name, description string
		lent                  []string // Given: 利用者Aが延滞している蔵書
		first, second         operation
		waits                 bool  // 後の操作が、先の操作のコミットを待つか
		firstErr              error // 先の操作を、コミットせずに取り消す理由
		wantErr               error // 後の操作の答え
	}{
		{
			id: "b6e2d1", name: "同じ人が同じ蔵書を二台で借りても、貸出は一件である",
			description: `Given: 蔵書Xは空き
When: 利用者Aが蔵書Xを借りる操作のコミットの前に、利用者Aがもう一台で蔵書Xを借りる
Then: 後の操作は先の操作を待ち、貸出中で断る`,
			first: operation{"A", "X"}, second: operation{"A", "X"}, waits: true, wantErr: item.ErrItemOnLoan,
		},
		{
			id: "b6e2d2", name: "二人が同じ蔵書を借りる時、一意索引で待った後も、貸出中と答える",
			description: `Given: 蔵書Xは空き
When: 利用者Aが蔵書Xを借りる操作のコミットの前に、利用者Bが蔵書Xを空きと読んで借りる
Then: 後の操作は先の操作を待ち、やり直さずに貸出中で断る`,
			first: operation{"A", "X"}, second: operation{"B", "X"}, waits: true, wantErr: item.ErrItemOnLoan,
		},
		{
			id: "b6e2d3", name: "先に借りる操作が取り消されたら、待っていた人が借りられる",
			description: `Given: 蔵書Xは空き
When: 利用者Aが蔵書Xを借りる操作のコミットの前に、利用者Bが蔵書Xを借り、利用者Aの操作が取り消される
Then: 利用者Bの操作は待った後に成立する`,
			first: operation{"A", "X"}, second: operation{"B", "X"}, waits: true, firstErr: undone,
		},
		{
			id: "b6e2d4", name: "遅れた返却を二台で同時に確定しても、返却も貸出停止も一件である",
			description: `Given: 利用者Aは蔵書Xを延滞している
When: 蔵書Xを返す操作のコミットの前に、もう一台で同じ貸出を返す
Then: 後の操作は先の操作を待ち、先に変わったと断る`,
			lent: []string{"X"}, first: operation{"", "X"}, second: operation{"", "X"}, waits: true, wantErr: item.ErrItemChanged,
		},
		{
			id: "b6e2d5", name: "借りる操作と、ほかの人の遅れた返却は、待たせ合わない",
			description: `Given: 利用者Aは蔵書Xを延滞していて、蔵書Yは空き
When: 利用者Bが蔵書Yを借りる操作のコミットの前に、蔵書Xを返す
Then: 返す操作は待たずに成立する`,
			lent: []string{"X"}, first: operation{"B", "Y"}, second: operation{"", "X"},
		},
		{
			id: "b6e2d6", name: "遅れた返却のコミットの前に借りる人は、延滞で断る",
			description: `Given: 利用者Aは蔵書Xを延滞していて、蔵書Yは空き
When: 蔵書Xを返す操作のコミットの前に、利用者Aが蔵書Yを借りる
Then: 借りる操作は待たずに、延滞で断る`,
			lent: []string{"X"}, first: operation{"", "X"}, second: operation{"A", "Y"}, wantErr: borrower.ErrOverdue,
		},
		{
			id: "b6e2d7", name: "返却のコミットの前に、次の人には貸さない",
			description: `Given: 蔵書Xは利用者Aに貸出中
When: 蔵書Xを返す操作のコミットの前に、利用者Bが蔵書Xを借りる
Then: 借りる操作は待たずに、貸出中で断る`,
			lent: []string{"X"}, first: operation{"", "X"}, second: operation{"B", "X"}, wantErr: item.ErrItemOnLoan,
		},
		{
			id: "b6e2d8", name: "同じ人の遅れた返却が二つ重なっても、どちらも成立する",
			description: `Given: 利用者Aは蔵書Xと蔵書Yを延滞している
When: 蔵書Xを返す操作のコミットの前に、蔵書Yを返す
Then: 後の操作は待たずに成立し、貸出停止は二件になる`,
			lent: []string{"X", "Y"}, first: operation{"", "X"}, second: operation{"", "Y"},
		},
		{
			id: "b6e2d9", name: "違う人が違う蔵書を借りる操作は、待たせ合わない",
			description: `Given: 蔵書Xと蔵書Yは空き
When: 利用者Aが蔵書Xを借りる操作のコミットの前に、利用者Bが蔵書Yを借りる
Then: 後の操作は待たずに成立する`,
			first: operation{"A", "X"}, second: operation{"B", "Y"},
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			ctx, s := integrationtest.NewScenario(t)
			observer, err := db.Reader.Acquire(ctx)
			require.NoError(t, err)
			t.Cleanup(observer.Release)
			scene := newOverlap(ctx, t, db, tt.lent...)
			held := integrationtest.NewTurn()
			pids := [2]chan int32{make(chan int32, 1), make(chan int32, 1)}
			first := scene.prepare(ctx, t, db, tt.first, pids[0], func(ctx context.Context) error {
				if err := held.Pause(ctx); err != nil {
					return err
				}
				return tt.firstErr
			})
			second := scene.prepare(ctx, t, db, tt.second, pids[1], written)

			firstReply := integrationtest.Launch(ctx, s, first)
			integrationtest.Receive(t, ctx, "先の操作が書いた", held.Arrived)
			secondReply := integrationtest.Launch(ctx, s, second)
			var got error
			if tt.waits {
				integrationtest.WaitBlocked(t, ctx, observer,
					integrationtest.Receive(t, ctx, "待つ側の PID", pids[1]), integrationtest.Receive(t, ctx, "待たせる側の PID", pids[0]), secondReply)
			} else {
				got = integrationtest.Receive(t, ctx, "後の操作が、先の操作のコミットを待たずに終わる", secondReply).Err
			}
			close(held.Proceed)
			require.ErrorIs(t, integrationtest.Receive(t, ctx, "先の操作の応答", firstReply).Err, tt.firstErr)
			if tt.waits {
				got = integrationtest.Receive(t, ctx, "後の操作の応答", secondReply).Err
			}

			require.ErrorIs(t, got, tt.wantErr)
			builders.RequireConsistent(ctx, t, db)
			// 成立した操作の数だけ、貸出と返却が増えている。
			loans, returns := len(tt.lent), 0
			for op, err := range map[*operation]error{&tt.first: tt.firstErr, &tt.second: tt.wantErr} {
				switch {
				case err != nil:
				case op.member == "":
					returns++
				default:
					loans++
				}
			}
			var gotLoans, gotReturns, gotSuspensions int
			require.NoError(t, observer.QueryRow(ctx, "SELECT (SELECT count(*) FROM loan), (SELECT count(*) FROM item_returned), (SELECT count(*) FROM member_suspended)").
				Scan(&gotLoans, &gotReturns, &gotSuspensions))
			require.Equal(t, [3]int{loans, returns, returns}, [3]int{gotLoans, gotReturns, gotSuspensions}, "貸出、返却、貸出停止の件数")
		})
	}
}

// TestWritesAreAllOrNothing は、書く途中で失敗した操作が、一行も残さないことを確かめる。
func TestWritesAreAllOrNothing(t *testing.T) {
	t.Parallel()
	borrow, giveBack := operation{"B", "Y"}, operation{"", "X"}
	tests := []struct {
		id, name, description string
		op                    operation
		refusing              string // 書き込みを拒む表。空なら、書き終えた後に接続を切る
	}{
		{
			id: "f3a905", name: "貸したことを書けなければ、貸出も残らない",
			description: `Given: 蔵書Yは空きで、貸したことの表が書き込みを拒む
When: 蔵書Yを借りる
Then: 失敗し、どの表も変わらない`,
			op: borrow, refusing: "item_lent",
		},
		{
			id: "f3a906", name: "返されたことを書けなければ、貸出中のままである",
			description: `Given: 利用者Aは蔵書Xを延滞していて、返されたことの表が書き込みを拒む
When: 蔵書Xを返す
Then: 失敗し、どの表も変わらない`,
			op: giveBack, refusing: "item_returned",
		},
		{
			id: "f3a907", name: "貸出停止を書けなければ、返したことにもしない",
			description: `Given: 利用者Aは蔵書Xを延滞していて、貸出停止の表が書き込みを拒む
When: 蔵書Xを返す
Then: 失敗し、どの表も変わらない`,
			op: giveBack, refusing: "member_suspended",
		},
		{
			id: "f3a903", name: "貸出停止の原因を書けなければ、返却も貸出停止も残らない",
			description: `Given: 利用者Aは蔵書Xを延滞していて、貸出停止の原因の表が書き込みを拒む
When: 蔵書Xを返す
Then: 失敗し、どの表も変わらない`,
			op: giveBack, refusing: "late_return_suspension",
		},
		{
			id: "f3a908", name: "借りる操作のコミットの前に接続が切れたら、何も残らない",
			description: `Given: 蔵書Yは空き
When: 蔵書Yを借りる操作が書き終えた後、コミットの前に接続が切れる
Then: 失敗し、どの表も変わらない`,
			op: borrow,
		},
		{
			id: "f3a909", name: "返す操作のコミットの前に接続が切れたら、何も残らない",
			description: `Given: 利用者Aは蔵書Xを延滞している
When: 蔵書Xを返す操作が書き終えた後、コミットの前に接続が切れる
Then: 失敗し、どの表も変わらない`,
			op: giveBack,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			db := suite.NewDatabase(t)
			ctx := t.Context()
			scene := newOverlap(ctx, t, db, "X")
			pid := make(chan int32, 1)
			after := written
			if tt.refusing != "" {
				// 既にある行には当てず、これから書く行だけを拒む。
				_, err := db.Reader.Exec(ctx, "ALTER TABLE "+tt.refusing+" ADD CONSTRAINT refuse_for_test CHECK (false) NOT VALID")
				require.NoError(t, err)
				t.Cleanup(func() {
					if t.Failed() {
						return // 失敗時は DB ごと破棄する
					}
					cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
					defer cancel()
					_, err := db.Reader.Exec(cleanup, "ALTER TABLE "+tt.refusing+" DROP CONSTRAINT refuse_for_test")
					require.NoError(t, err)
				})
			} else {
				after = func(ctx context.Context) error {
					var closed bool
					return db.Reader.QueryRow(ctx, "SELECT pg_terminate_backend($1, 5000)", <-pid).Scan(&closed)
				}
			}
			execute := scene.prepare(ctx, t, db, tt.op, pid, after)
			before := dbassert.RowDigestsExcept(t, db.Reader)

			_, err := execute(ctx)

			if tt.refusing != "" {
				require.Equal(t, "23514", rdb.SQLState(err))
			} else {
				require.ErrorIs(t, err, errors.ErrOutcomeUnknown)
			}
			require.Equal(t, before, dbassert.RowDigestsExcept(t, db.Reader))
		})
	}
}
