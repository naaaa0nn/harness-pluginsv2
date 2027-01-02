package integrationtest

import (
	"context"
	"sync"
	"testing"
	"time"
)

// Turn は、SQL の外で、操作を一度だけ止める。SQL の前で止めるなら interleave を使う。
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
