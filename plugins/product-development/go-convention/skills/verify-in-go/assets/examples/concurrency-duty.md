# ユースケースで、二つの操作の割り込みを確かめる

当番から離脱した後も、一人以上が残る。訓練の参加記録は二人分を同じトランザクションで確定する。当番のユースケースの外部テスト package に置き、[同期の部品](concurrency-tools.md)を使う。この例のテストは `command_test` に置く。[テスト用の DB](../../references/database-tests.md)で起動した PostgreSQL に、次のマイグレーションを適用する。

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
| `TestLeaveShiftPreservesOnDuty` | 二人の離脱操作について、各操作の初回試行でリポジトリの二つのメソッドを呼び出す要求順を全六通り列挙した範囲で、応答とコミット後の行の組が A→B または B→A の直列実行結果と一致する | 三人以上、他経路の更新、SQL 文の内部での割り込み |
| `TestFinishDrillCommitsBothAfterDeadlock` | 二つのトランザクションが行を逆順に更新してデッドロック（`40P01`）が起きても、どちらがアボートするかによらず、`tx.Manager` がアボートされた操作を最初からリトライし、両方の操作が訓練の参加記録を二人分ずつ確定する | バックオフやリトライ上限 |

`TestLeaveShiftPreservesOnDuty` の分離レベルを一段下げる実験では、検証用にコピーしたコードで PostgreSQL に送る `BEGIN` の `SERIALIZABLE` だけを `REPEATABLE READ` に置き換える。リポジトリの指定検査を通った後に、実際の DB の分離性が不足する場面を確かめる。列挙した順序の中に、二つの離脱操作が別々の行を更新でき、当番が一人も残らなくなる順序がある。[PostgreSQL 18 の分離性](https://www.postgresql.org/docs/18/transaction-iso.html)

```go
package command_test

import (
	"context"
	"fmt"
	"log/slog"
	"strings"
	"sync/atomic"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
)

var errLastOnDuty = errors.Define(errors.ErrPrecondition, "last_on_duty", "当番を一人は残す")

type shiftRepository interface {
	OnDuty(context.Context) (int, error)
	Leave(context.Context, int) error
}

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

func leaveShift(ctx context.Context, manager *tx.Manager, repo shiftRepository, member int) (bool, error) {
	return manager.Run(ctx, tx.Options{Isolation: tx.Serializable}, func(ctx context.Context) (bool, error) {
		count, err := repo.OnDuty(ctx)
		if err != nil {
			return false, err
		}
		if count <= 1 {
			return false, errLastOnDuty
		}
		err = repo.Leave(ctx, member)
		return err == nil, err
	})
}

type steppedShift struct {
	shiftRepository
	read, write *integrationtest.Turn
	pids        chan int32
	attempts    atomic.Int32
}

func (r *steppedShift) OnDuty(ctx context.Context) (int, error) {
	if r.attempts.Add(1) == 1 {
		pid, err := integrationtest.BackendPID(ctx)
		if err != nil {
			return 0, err
		}
		r.pids <- pid
	}
	if err := r.read.Pause(ctx); err != nil {
		return 0, err
	}
	return r.shiftRepository.OnDuty(ctx)
}

func (r *steppedShift) Leave(ctx context.Context, member int) error {
	if err := r.write.Pause(ctx); err != nil {
		return err
	}
	return r.shiftRepository.Leave(ctx, member)
}

// nextStep は、次のメソッドの呼び出しか操作終了まで進んだか、相手のロックで止まったかを返す。
// ロックで止まった側には次の手を許さず、相手の手を先に実行する。
func nextStep(t *testing.T, ctx context.Context, observer *pgxpool.Conn, waiter, other int32, ready, ended <-chan struct{}) bool {
	t.Helper()
	poll := time.NewTicker(5 * time.Millisecond)
	defer poll.Stop()
	for {
		select {
		case <-ready:
			return false
		case <-ended:
			return false
		case <-ctx.Done():
			t.Fatalf("PID %d の完了: %v", waiter, ctx.Err())
		default:
		}
		var blocked bool
		require.NoError(t, observer.QueryRow(ctx, "SELECT $2 = ANY(pg_blocking_pids($1))", waiter, other).Scan(&blocked),
			"PID %d が PID %d を待つことの観測", waiter, other)
		if blocked {
			return true
		}
		select {
		case <-ready:
			return false
		case <-ended:
			return false
		case <-ctx.Done():
			t.Fatalf("PID %d の完了: %v", waiter, ctx.Err())
		case <-poll.C:
		}
	}
}

func shiftFixture(t *testing.T, ctx context.Context) (*tx.Manager, postgresShift, *pgxpool.Conn) {
	t.Helper()
	db := suite.NewDatabase(t)
	pool := db.Client()
	require.GreaterOrEqual(t, pool.Config().MaxConns, int32(3))
	manager := tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler))
	observer, err := db.Reader.Acquire(ctx)
	require.NoError(t, err)
	t.Cleanup(observer.Release)
	repo := postgresShift{shiftID: uuid.New().String()}
	// 当番表を作る業務は例の外にある。ケースごとに新しい勤務帯を開始する。
	_, err = observer.Exec(ctx, "INSERT INTO duty_roster (shift_id, member, on_duty) VALUES ($1, 0, true), ($1, 1, true)", repo.shiftID)
	require.NoError(t, err)
	return manager, repo, observer
}

func TestLeaveShiftPreservesOnDuty(t *testing.T) {
	t.Parallel()
	// メソッド二つずつの最初の試行。A と B を二つずつ配置する全六通り。
	orders := []string{"AABB", "ABAB", "ABBA", "BBAA", "BABA", "BAAB"}
	var overlapped, waited, retries, accepted, refused int
	for _, order := range orders { //nolint:paralleltest // 全六通りの集計を最後に確かめる
		t.Run(order, func(t *testing.T) {
			ctx, s := integrationtest.NewScenario(t)
			manager, repo, observer := shiftFixture(t, ctx)
			var ports [2]*steppedShift
			var results [2]chan integrationtest.Reply[bool]
			var ended [2]chan struct{}
			var pids [2]int32
			start := func(i int) {
				ports[i] = &steppedShift{shiftRepository: repo, read: integrationtest.NewTurn(), write: integrationtest.NewTurn(), pids: make(chan int32, 1)}
				results[i], ended[i] = make(chan integrationtest.Reply[bool], 1), make(chan struct{})
				s.Go(func() {
					defer close(ended[i])
					ok, err := leaveShift(ctx, manager, ports[i], i)
					results[i] <- integrationtest.Reply[bool]{Value: ok, Err: err}
				})
				integrationtest.Receive(t, ctx, "読み取り直前", ports[i].read.Arrived)
				pids[i] = integrationtest.Receive(t, ctx, "初回試行の PID", ports[i].pids)
			}

			var steps [2]int
			var readBeforeWrite, deferred [2]bool
			var actual strings.Builder
			startWrite := func(i int) bool {
				select {
				case <-ended[i]:
					return true // 読み取りで拒否され、書き込みの手は無くなった
				case <-ports[i].write.Arrived:
					actual.WriteByte(byte('A' + i))
					close(ports[i].write.Proceed)
					if nextStep(t, ctx, observer, pids[i], pids[1-i], nil, ended[i]) {
						waited++
					}
					return true
				default:
					return false // 読み取りがまだ終わっていない
				}
			}
			for _, actor := range order {
				i := int(actor - 'A')
				if steps[i] == 0 {
					start(i)
					actual.WriteByte(byte(actor))
					close(ports[i].read.Proceed)
					if nextStep(t, ctx, observer, pids[i], pids[1-i], ports[i].write.Arrived, ended[i]) {
						waited++
					}
					select {
					case <-ports[i].write.Arrived:
						readBeforeWrite[i] = steps[1-i] < 2
					default:
					}
				} else {
					deferred[i] = !startWrite(i)
				}
				steps[i]++
				other := 1 - i
				if deferred[other] {
					deferred[other] = !startWrite(other)
				}
			}
			for i, delayed := range deferred {
				if delayed {
					select {
					case <-ended[i]:
					case <-ports[i].write.Arrived:
						startWrite(i)
					case <-ctx.Done():
						t.Fatalf("ロック待ちだった操作 %d の再開。要求順=%s 許可順=%s: %v", i, order, actual.String(), ctx.Err())
					}
				}
			}
			t.Logf("要求順=%s 呼び出しの許可順=%s", order, actual.String())

			var got [2]integrationtest.Reply[bool]
			var stored [2]bool
			for i, result := range results {
				got[i] = integrationtest.Receive(t, ctx, fmt.Sprintf("操作 %d の応答", i), result)
				require.NoError(t, observer.QueryRow(ctx, "SELECT on_duty FROM duty_roster WHERE shift_id=$1 AND member=$2", repo.shiftID, i).Scan(&stored[i]))
				retries += int(ports[i].attempts.Load()) - 1
			}
			if readBeforeWrite[0] && readBeforeWrite[1] {
				overlapped++
			}
			require.True(t, stored[0] || stored[1], "業務違反 %s: 当番が一人も残らない。応答=%+v 行=%v", order, got, stored)
			// 決まりから得た A→B と B→A の二通り。応答と行の組で比べる。
			require.NotEqual(t, stored[0], stored[1], "当番が一人だけ離脱する")
			winner := 0
			if stored[0] {
				winner = 1
			}
			require.Equal(t, integrationtest.Reply[bool]{Value: true}, got[winner])
			require.False(t, got[1-winner].Value)
			require.ErrorIs(t, got[1-winner].Err, errLastOnDuty)
			accepted++
			refused++
		})
	}
	require.Positive(t, overlapped, "割り込みを一度も実行していない")
	t.Logf("順序=%d 割り込み=%d ロック待ち=%d リトライ=%d 受理=%d 拒否=%d", len(orders), overlapped, waited, retries, accepted, refused)
}

type drillRepository interface {
	RecordDrill(context.Context, int) error
}

func (r postgresShift) RecordDrill(ctx context.Context, member int) error {
	q, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return err
	}
	_, err = q.Exec(ctx, "UPDATE duty_roster SET drills=drills+1 WHERE shift_id=$1 AND member=$2", r.shiftID, member)
	return rdb.Translate(ctx, err, nil)
}

// finishDrill は、訓練の参加記録を二人分まとめて確定する。
func finishDrill(ctx context.Context, manager *tx.Manager, repo drillRepository, first, second int) (int, error) {
	return manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (int, error) {
		if err := repo.RecordDrill(ctx, first); err != nil {
			return 0, err
		}
		if err := repo.RecordDrill(ctx, second); err != nil {
			return 0, err
		}
		return 2, nil
	})
}

type pausedDrill struct {
	drillRepository
	first    int
	held     *integrationtest.Turn
	pids     chan int32
	hasCycle *atomic.Bool
}

func (r pausedDrill) RecordDrill(ctx context.Context, member int) error {
	err := r.drillRepository.RecordDrill(ctx, member)
	if rdb.SQLState(err) == "40P01" {
		r.hasCycle.Store(true)
	}
	if err != nil || member != r.first {
		return err
	}
	pid, err := integrationtest.BackendPID(ctx)
	if err != nil {
		return err
	}
	select {
	case r.pids <- pid:
	default:
	}
	return r.held.Pause(ctx)
}

func TestFinishDrillCommitsBothAfterDeadlock(t *testing.T) {
	t.Parallel()
	// A と B のどちらの二手目を先に許すかも入れ替える。
	for _, first := range []int{0, 1} {
		t.Run(fmt.Sprintf("%dの二手目が先", first), func(t *testing.T) {
			t.Parallel()
			ctx, s := integrationtest.NewScenario(t)
			manager, repo, observer := shiftFixture(t, ctx)
			var seenDeadlock atomic.Bool
			ports := [2]pausedDrill{
				{repo, 0, integrationtest.NewTurn(), make(chan int32, 1), &seenDeadlock},
				{repo, 1, integrationtest.NewTurn(), make(chan int32, 1), &seenDeadlock},
			}
			var done [2]<-chan integrationtest.Reply[int]
			var pids [2]int32
			for i, drill := range ports {
				done[i] = integrationtest.Launch(ctx, s, func(ctx context.Context) (int, error) {
					return finishDrill(ctx, manager, drill, i, 1-i)
				})
			}
			for i, drill := range ports {
				integrationtest.Receive(t, ctx, "両方が一つ目の行を更新した", drill.held.Arrived)
				pids[i] = integrationtest.Receive(t, ctx, "更新した側の PID", drill.pids)
			}

			close(ports[first].held.Proceed)
			integrationtest.WaitBlocked(t, ctx, observer, pids[first], pids[1-first], done[first])
			close(ports[1-first].held.Proceed)

			for i, result := range done {
				got := integrationtest.Receive(t, ctx, fmt.Sprintf("操作 %d の確定", i), result)
				require.NoError(t, got.Err)
				require.Equal(t, 2, got.Value)
			}
			require.True(t, seenDeadlock.Load(), "ロックの循環で 40P01 が起きていない")
			for i := range 2 {
				var drills int
				require.NoError(t, observer.QueryRow(ctx, "SELECT drills FROM duty_roster WHERE shift_id=$1 AND member=$2", repo.shiftID, i).Scan(&drills))
				require.Equal(t, 2, drills, "各参加者に二件分を記録する")
			}
		})
	}
}
```
