# 同期点と PostgreSQL のロック待ちの観測

`internal/crosscutting/integrationtest` に置き、リポジトリとユースケースから使う。テストは並行する操作ごとに同期点 `Turn` を作り、テスト本体で `Proceed` を閉じて待機中の操作を再開する。失敗で抜けた時は ctx をキャンセルして全員の終了を待つ。

このコードが示すことは、指定した PID が指定した相手のロックを待ったかを、接続の遅さと区別して観測できることである。呼んだメソッドの業務結果は、呼び出すテストが判定する。

```go
package integrationtest

import (
	"context"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/rdb"
)

type Turn struct {
	Arrived chan struct{}
	Proceed chan struct{}
	once    sync.Once
}

func NewTurn() *Turn {
	return &Turn{Arrived: make(chan struct{}), Proceed: make(chan struct{})}
}

// Pause は一回目だけ止め、リトライでは通す。同じメソッドを呼ぶ操作ごとに作る。
func (s *Turn) Pause(ctx context.Context) error {
	first := false
	s.once.Do(func() {
		first = true
		close(s.Arrived)
	})
	if first {
		select {
		case <-s.Proceed:
		case <-ctx.Done():
		}
	}
	return ctx.Err()
}

type Scenario struct {
	workers sync.WaitGroup
}

func NewScenario(t *testing.T) (context.Context, *Scenario) {
	t.Helper()
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	s := &Scenario{}
	t.Cleanup(func() {
		cancel() // すべての停止点を解放し、DB の呼び出しにも中断を伝える
		s.workers.Wait()
	})
	return ctx, s
}

// Go は、操作終了を片付けで待つ goroutine を起こす。
func (s *Scenario) Go(work func()) {
	s.workers.Go(work)
}

type Reply[T any] struct {
	Value T
	Err   error
}

func Launch[T any](ctx context.Context, s *Scenario, work func(context.Context) (T, error)) <-chan Reply[T] {
	done := make(chan Reply[T], 1)
	s.Go(func() {
		value, err := work(ctx)
		done <- Reply[T]{value, err}
	})
	return done
}

func Receive[T any](t *testing.T, ctx context.Context, stage string, ready <-chan T) T {
	t.Helper()
	select {
	case value := <-ready:
		return value
	case <-ctx.Done():
		t.Fatalf("%s: %v", stage, ctx.Err())
		var zero T
		return zero
	}
}

func BackendPID(ctx context.Context) (int32, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return 0, err
	}
	var pid int32
	err = executor.QueryRow(ctx, "SELECT pg_backend_pid()").Scan(&pid)
	return pid, err
}

func WaitBlocked[T any](t *testing.T, ctx context.Context, observer *pgxpool.Conn, waiter, holder int32, completed <-chan Reply[T]) {
	t.Helper()
	poll := time.NewTicker(5 * time.Millisecond)
	defer poll.Stop()
	for {
		var blocked bool
		err := observer.QueryRow(ctx, "SELECT $2 = ANY(pg_blocking_pids($1))", waiter, holder).Scan(&blocked)
		require.NoError(t, err, "PID %d が PID %d を待つことの観測", waiter, holder)
		if blocked {
			return
		}
		select {
		case early := <-completed:
			t.Fatalf("PID %d が PID %d のロックを待たずに完了: %+v", waiter, holder, early)
		case <-ctx.Done():
			t.Fatalf("PID %d が PID %d を待たなかった: %v", waiter, holder, ctx.Err())
		case <-poll.C:
		}
	}
}
```
