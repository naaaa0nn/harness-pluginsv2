// Package lending は、実行記録の例を動かすための、メモリ上の貸出である。
package lending

import (
	"context"
	"errors"
	"os"
	"slices"
	"sync"
	"testing"
	"time"
)

// 貸出を断る理由。
var (
	ErrAlreadyBorrowed  = errors.New("already_borrowed")
	ErrLoanLimitReached = errors.New("loan_limit_reached")
)

// Service は、一人の借り手の貸出を持つ。環境変数 WITHOUT_GUARD があれば、同時の貸出を防がない。
type Service struct {
	guard   sync.Mutex
	data    sync.Mutex
	held    []int
	reached map[int]chan struct{}
	pause   map[int]chan struct{}
}

// New は、貸出の無い借り手を返す。
func New() *Service {
	reached := map[int]chan struct{}{1: make(chan struct{}), 2: make(chan struct{}), 3: make(chan struct{})}
	return &Service{reached: reached, pause: map[int]chan struct{}{}}
}

// PauseAfterRead は、item の貸出を読み取りの直後で止める。
func (s *Service) PauseAfterRead(item int) (reached <-chan struct{}, release chan<- struct{}) {
	s.pause[item] = make(chan struct{})
	return s.reached[item], s.pause[item]
}

// WaitReadOrBlocked は、item の貸出が読み終えるか、先の貸出を待つまで待つ。
func (s *Service) WaitReadOrBlocked(t *testing.T, item int) {
	t.Helper()
	select {
	case <-s.reached[item]:
	case <-time.After(10 * time.Second):
		t.Error("読み取りにもロック待ちにも届かない")
	}
}

// Borrow は、二冊までの上限を確かめて貸す。
func (s *Service) Borrow(_ context.Context, item int) error {
	signal := sync.OnceFunc(func() { close(s.reached[item]) })
	if os.Getenv("WITHOUT_GUARD") == "" {
		if !s.guard.TryLock() {
			signal()
			s.guard.Lock()
		}
		defer s.guard.Unlock()
	}
	seen := s.HeldItems(context.Background())
	signal()
	if release, ok := s.pause[item]; ok {
		<-release
	}
	if slices.Contains(seen, item) {
		return ErrAlreadyBorrowed
	}
	if len(seen) >= 2 {
		return ErrLoanLimitReached
	}
	s.data.Lock()
	defer s.data.Unlock()
	s.held = append(s.held, item)
	return nil
}

// HeldItems は、借りている蔵書を返す。
func (s *Service) HeldItems(context.Context) []int {
	s.data.Lock()
	defer s.data.Unlock()
	return slices.Clone(s.held)
}
