# 二つの操作の順の総当たりと、デッドロックの後のリトライを確かめる

一つの勤務帯に二人が当番として入っている。この例は、次の二つの決まりを確かめる。

- **離脱**：当番から離脱した後も、一人以上が残る。
- **訓練**：一回の訓練で、二人の参加回数を同じトランザクションで一つずつ増やす。例では、別々の二回の訓練を同時に記録する。

[割り込みの順を決める部品](../../references/concurrency-tests.md#割り込みの順を決める部品)を使い、止める所は `BEGIN` と `COMMIT` を含む SQL を送る直前である。一つのファイルで読めるように、離脱と訓練の操作もテストの中に書いた。自分の業務では、本番のユースケースを呼ぶ。テストは、そのユースケースの外部テスト package（この例では `command_test`）に置く。

[テスト用の DB](../../references/database-tests.md)で起動した PostgreSQL に、次のマイグレーションを適用する。`tx.Serializable` と `rdb.SerializableExecutorFromContext` は、全部の層の見本には無い。[分離レベルの決まり](../../../implement-in-go/SKILL.md#いつも守ること)からたどれる「直列化可能な分離レベルの規約」に従って足す。`suite` は、見本の `usecase/command/main_test.go` と同じく、package の `TestMain` で用意する。

```sql
-- ロングタームイベント：ある当番に、ある人が入っている
CREATE TABLE duty_roster (
  shift_id uuid NOT NULL,
  member int NOT NULL,
  on_duty boolean NOT NULL,
  drills int NOT NULL DEFAULT 0,
  PRIMARY KEY (shift_id, member)
);
```

| テスト | このテストが示すこと | 示さないこと |
|---|---|---|
| `TestLeaveShiftPreservesOnDuty` | 二人の離脱操作を、切り替え二回以下のすべての順で進めても、応答とコミット後の行の組が A→B または B→A の直列実行結果と一致する | 切り替え三回以上の順、三人以上、他経路の更新、SQL 文の内部での割り込み |
| `TestFinishDrillCommitsBothAfterDeadlock` | 二つのトランザクションが行を逆順に更新してデッドロック（`40P01`）が起きても、どちらがアボートするかによらず、`tx.Manager` がアボートされた操作を最初からリトライし、両方の操作が二人の参加回数を一つずつ増やして確定する | バックオフやリトライ上限 |

`TestLeaveShiftPreservesOnDuty` の分離レベルを一段下げる実験では、作業用にコピーした `tx` package で、PostgreSQL に送る `BEGIN` の `SERIALIZABLE` だけを `REPEATABLE READ` に置き換える。リポジトリは、渡された `tx.Options` が `Serializable` かを確かめるので、`tx.Options` を変えると DB へ届く前に断られる。`BEGIN` だけを替えると、DB の分離性が足りない時を試せる。試す順の中に、二つの離脱操作が別々の行を更新でき、当番が一人も残らなくなる順がある。[PostgreSQL 18 の分離性](https://www.postgresql.org/docs/18/transaction-iso.html)

```go
package command_test

import (
	"context"
	"log/slog"
	"testing"
	"uuid"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/integrationtest/interleave"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
)

var errLastOnDuty = errors.Define(errors.ErrPrecondition, "last_on_duty", "当番を一人は残す")

type postgresShift struct{ shiftID string }

func (r postgresShift) OnDuty(ctx context.Context) (int, error) {
	q, err := rdb.SerializableExecutorFromContext(ctx)
	if err != nil {
		return 0, err
	}
	var count int
	err = q.QueryRow(ctx, "SELECT count(*) FROM duty_roster WHERE shift_id=$1 AND on_duty", r.shiftID).Scan(&count)
	return count, rdb.Translate(ctx, err, nil)
}

func (r postgresShift) Leave(ctx context.Context, member int) error {
	q, err := rdb.SerializableExecutorFromContext(ctx)
	if err != nil {
		return err
	}
	_, err = q.Exec(ctx, "UPDATE duty_roster SET on_duty=false WHERE shift_id=$1 AND member=$2", r.shiftID, member)
	return rdb.Translate(ctx, err, nil)
}

func leaveShift(ctx context.Context, manager *tx.Manager, repo postgresShift, member int) error {
	_, err := manager.Run(ctx, tx.Options{Isolation: tx.Serializable}, func(ctx context.Context) (struct{}, error) {
		count, err := repo.OnDuty(ctx)
		if err != nil {
			return struct{}{}, err
		}
		if count <= 1 {
			return struct{}{}, errLastOnDuty
		}
		return struct{}{}, repo.Leave(ctx, member)
	})
	return err
}

// newShift は、二人が当番に入っている勤務帯を、ケースごとの DB に作る。
func newShift(t *testing.T) (*interleave.Race, *tx.Manager, postgresShift, *pgxpool.Pool) {
	t.Helper()
	db := suite.NewDatabase(t)
	repo := postgresShift{shiftID: uuid.New().String()}
	_, err := db.Reader.Exec(t.Context(), "INSERT INTO duty_roster (shift_id, member, on_duty) VALUES ($1, 0, true), ($1, 1, true)", repo.shiftID)
	require.NoError(t, err)
	race := interleave.New(t, db)
	return race, tx.NewPostgresManager(race.Pool(), slog.New(slog.DiscardHandler)), repo, db.Reader
}

func TestLeaveShiftPreservesOnDuty(t *testing.T) {
	t.Parallel()
	interleave.Explore(t, 2, func(t *testing.T, order *interleave.Order) {
		race, manager, repo, reader := newShift(t)
		leave := func(member int) interleave.Operation {
			return func(ctx context.Context) error { return leaveShift(ctx, manager, repo, member) }
		}

		answers := race.Follow(order, leave(0), leave(1))

		// 決まりから得た A→B と B→A の二通り。応答と行の組で比べる。
		left := 0
		if answers[0] != nil {
			left = 1
		}
		require.NoError(t, answers[left])
		require.ErrorIs(t, answers[1-left], errLastOnDuty)
		var remaining []int32
		require.NoError(t, reader.QueryRow(t.Context(), "SELECT array_agg(member) FROM duty_roster WHERE shift_id=$1 AND on_duty", repo.shiftID).Scan(&remaining))
		require.Equal(t, []int32{int32(1 - left)}, remaining, "断られた人だけが当番に残る")
	})
}

func (r postgresShift) RecordDrill(ctx context.Context, member int) error {
	q, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return err
	}
	_, err = q.Exec(ctx, "UPDATE duty_roster SET drills=drills+1 WHERE shift_id=$1 AND member=$2", r.shiftID, member)
	return rdb.Translate(ctx, err, nil)
}

// finishDrill は、一回の訓練について、二人の参加回数をまとめて増やす。
func finishDrill(ctx context.Context, manager *tx.Manager, repo postgresShift, first, second int) error {
	_, err := manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (struct{}, error) {
		if err := repo.RecordDrill(ctx, first); err != nil {
			return struct{}{}, err
		}
		return struct{}{}, repo.RecordDrill(ctx, second)
	})
	return err
}

func TestFinishDrillCommitsBothAfterDeadlock(t *testing.T) {
	t.Parallel()
	race, manager, repo, reader := newShift(t)
	drill := func(first, second int) interleave.Operation {
		return func(ctx context.Context) error { return finishDrill(ctx, manager, repo, first, second) }
	}
	a, b := race.Start(drill(0, 1)), race.Start(drill(1, 0))
	a.StopAfter("SET drills") // 操作 A が、member 0 の行をロックした
	b.StopAfter("SET drills") // 操作 B が、member 1 の行をロックした
	a.WaitsFor(b)

	for _, err := range race.FinishAll() { // B も A を待ち、DB がデッドロックを解く
		require.NoError(t, err)
	}
	require.Contains(t, race.Refusals(), "40P01", "デッドロックが起きていない")
	var drills []int32
	require.NoError(t, reader.QueryRow(t.Context(), "SELECT array_agg(drills) FROM duty_roster WHERE shift_id=$1", repo.shiftID).Scan(&drills))
	require.Equal(t, []int32{2, 2}, drills, "二つの操作が、二人の回数を一つずつ増やす")
}
```
