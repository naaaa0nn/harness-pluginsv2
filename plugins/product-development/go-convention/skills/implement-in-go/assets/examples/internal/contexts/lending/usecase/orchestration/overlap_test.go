package orchestration_test

// BDD の資料: docs/lending/問題設定.md

import (
	"context"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/borrower"
	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/integrationtest/dbassert"
	"example.com/library/internal/crosscutting/integrationtest/interleave"
	"example.com/library/internal/crosscutting/rdb"
	sharedvo "example.com/library/internal/shared/vo"
)

// operation は、書く操作の一つである。member があれば借り、無ければ返す。
type operation struct{ member, item string }

// overlap は、利用者AとB、蔵書XとYを使う場面である。
type overlap struct {
	members map[string]sharedvo.MemberID
	items   map[string]sharedvo.ItemID
	now     fixedClock
}

// newOverlap は、lent の蔵書を、10月1日から利用者Aに貸している場面を作る。
func newOverlap(ctx context.Context, t *testing.T, db integrationtest.Database, lent ...string) overlap {
	t.Helper()
	o := overlap{
		members: map[string]sharedvo.MemberID{"A": sharedvo.NewMemberIDFromUUID(uuid.New()), "B": sharedvo.NewMemberIDFromUUID(uuid.New())},
		items:   map[string]sharedvo.ItemID{"X": sharedvo.NewItemIDFromUUID(uuid.New()), "Y": sharedvo.NewItemIDFromUUID(uuid.New())},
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

// start は、操作を始める。返す操作が指す貸出は、ここで読む。
func (o overlap) start(ctx context.Context, t *testing.T, db integrationtest.Database, race *interleave.Race, op operation) *interleave.Actor {
	t.Helper()
	if op.member == "" {
		return race.Start(returning(ctx, t, db, race, o.now, o.items[op.item]))
	}
	return race.Start(borrowing(race, o.now, o.members[op.member], o.items[op.item]))
}

// TestWritesOverlap は、先の操作が書いてからコミットするまでの間に、後の操作を始める。
func TestWritesOverlap(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		lent                  []string // Given: 利用者Aが延滞している蔵書
		first, second         operation
		waits                 bool  // 後の操作が、先の操作のコミットを待つか
		cut                   bool  // 先の操作の接続を、コミットの前に切るか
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
			id: "b6e2d3", name: "先に借りる操作の接続が切れたら、待っていた人が借りられる",
			description: `Given: 蔵書Xは空き
When: 利用者Aが蔵書Xを借りる操作のコミットの前に、利用者Bが蔵書Xを借り、利用者Aの操作の接続が切れる
Then: 利用者Bの操作は待った後に成立する`,
			first: operation{"A", "X"}, second: operation{"B", "X"}, waits: true, cut: true,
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
			ctx := t.Context()
			scene := newOverlap(ctx, t, db, tt.lent...)
			race := interleave.New(t, db)

			first := scene.start(ctx, t, db, race, tt.first)
			first.StopBeforeCommit()
			second := scene.start(ctx, t, db, race, tt.second)
			var firstErr, got error
			if tt.waits {
				second.WaitsFor(first)
			} else {
				got = second.Finish() // 先の操作のコミットを待たずに終わる
			}
			if tt.cut {
				first.Disconnect()
				firstErr = errors.ErrOutcomeUnknown
			}
			require.ErrorIs(t, first.Finish(), firstErr)
			if tt.waits {
				got = second.Finish()
			}

			require.ErrorIs(t, got, tt.wantErr)
			builders.RequireConsistent(ctx, t, db)
			// 成立した操作の数だけ、貸出と返却が増えている。
			loans, returns := len(tt.lent), 0
			for op, err := range map[*operation]error{&tt.first: firstErr, &tt.second: tt.wantErr} {
				switch {
				case err != nil:
				case op.member == "":
					returns++
				default:
					loans++
				}
			}
			var gotLoans, gotReturns, gotSuspensions int
			require.NoError(t, db.Reader.QueryRow(ctx, "SELECT (SELECT count(*) FROM loan), (SELECT count(*) FROM item_returned), (SELECT count(*) FROM member_suspended)").
				Scan(&gotLoans, &gotReturns, &gotSuspensions))
			require.Equal(t, [3]int{loans, returns, returns}, [3]int{gotLoans, gotReturns, gotSuspensions}, "貸出、返却、貸出停止の件数")
		})
	}
}

// TestWritesAfterSameRead は、二つの操作に同じ蔵書の状態を読ませ、先の操作がコミットしてから、後の操作に書かせる。
func TestWritesAfterSameRead(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		lent                  []string // Given: 利用者Aに貸出中の蔵書
		first, second         operation
		between               *operation // 先の操作のコミットの後、後の操作が書く前に終わる操作
		wantErr               error      // 後の操作の答え
		wantLoans             int        // 貸した事実の件数
		wantReturns           int        // 返した事実の件数
		wantHolder            string     // 蔵書Xを借りている利用者
	}{
		{
			id: "BDD-LENDING-012", name: "二人が同じ蔵書を同時に借りても、貸すのは一人だけである",
			description: `Given: 蔵書Aは空き
When: 利用者Aと利用者Bが、同時に蔵書Aを借りる
Then: 一方だけが成立し、もう一方は貸出中で断る`,
			first: operation{"A", "X"}, second: operation{"B", "X"}, wantErr: item.ErrItemOnLoan, wantLoans: 1, wantHolder: "A",
		},
		{
			id: "BDD-LENDING-013", name: "返却が重なっても、次の人の貸出は終わらない",
			description: `Given: 二台の貸出機が、利用者Aに貸出中の蔵書Aを返そうとしている
And: 一台目が返却を終え、続けて利用者Bが蔵書Aを借りた
When: 二台目が、利用者Aの貸出を見たまま返却を確定しようとする
Then: 二台目の返却は成立せず、蔵書Aは利用者Bに貸出中のままである`,
			lent: []string{"X"}, first: operation{"", "X"}, second: operation{"", "X"}, between: &operation{"B", "X"},
			wantErr: item.ErrItemChanged, wantLoans: 2, wantReturns: 1, wantHolder: "B",
		},
		{
			id: "4b7d10", name: "同じ貸出の返却が重なったら、返した事実は一件だけ残る",
			description: `Given: 蔵書Aは利用者Aに貸出中
When: 二つの操作が、同じ貸出を見てから、順に返却を確定する
Then: 後の返却は成立せず、返した事実は一件である`,
			lent: []string{"X"}, first: operation{"", "X"}, second: operation{"", "X"},
			wantErr: item.ErrItemChanged, wantLoans: 1, wantReturns: 1,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			ctx, db := t.Context(), suite.NewDatabase(t)
			scene := newOverlap(ctx, t, db, tt.lent...)
			race := interleave.New(t, db)

			first, second := scene.start(ctx, t, db, race, tt.first), scene.start(ctx, t, db, race, tt.second)
			first.StopAfter(readsItem)
			second.StopAfter(readsItem)
			require.NoError(t, first.Finish())
			if tt.between != nil {
				require.NoError(t, scene.start(ctx, t, db, race, *tt.between).Finish())
			}
			require.ErrorIs(t, second.Finish(), tt.wantErr)

			var loans, returns int
			var holders []string
			require.NoError(t, db.Reader.QueryRow(ctx, "SELECT (SELECT count(*) FROM loan), (SELECT count(*) FROM item_returned), ARRAY(SELECT member_id::text FROM loan WHERE status = 'on_loan')").Scan(&loans, &returns, &holders))
			require.Equal(t, [2]int{tt.wantLoans, tt.wantReturns}, [2]int{loans, returns}, "貸出と返却の件数")
			if tt.wantHolder == "" {
				require.Empty(t, holders)
			} else {
				require.Equal(t, []string{scene.members[tt.wantHolder].Value().String()}, holders)
			}
			builders.RequireConsistent(ctx, t, db)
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
			}
			before := dbassert.RowDigestsExcept(t, db.Reader)
			race := interleave.New(t, db)

			writing := scene.start(ctx, t, db, race, tt.op)
			if tt.refusing == "" {
				writing.StopBeforeCommit()
				writing.Disconnect()
			}
			err := writing.Finish()

			if tt.refusing != "" {
				require.Equal(t, "23514", rdb.SQLState(err))
			} else {
				require.ErrorIs(t, err, errors.ErrOutcomeUnknown)
			}
			require.Equal(t, before, dbassert.RowDigestsExcept(t, db.Reader))
		})
	}
}
