// Package interleave は、同時に動く操作を SQL 一文ずつ進め、割り込みの順を決めて試す。
//
// 本番のコードは包まない。Race の Pool で組み立てた操作は、どの SQL の前でも止まり、テストが進めるまで送らない。
// ロック待ちは、時間でなく pg_blocking_pids で見分ける。
package interleave

import (
	"context"
	"fmt"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/integrationtest"
)

const limit = 30 * time.Second

// errUnfinished は、操作が答えを返さずに goroutine を終えたことを表す。
var errUnfinished = errors.Define(errors.ErrInternal, "operation_unfinished", "操作が答えを返さずに終わった")

// Operation は、同時に動かす操作の一つである。受け取った ctx を、そのまま本番のコードへ渡す。
type Operation func(ctx context.Context) error

// Race は、一つの DB で同時に動く操作を進める。
type Race struct {
	t       *testing.T
	ctx     context.Context //nolint:containedctx // 一つのテストの間だけ使い、止まった操作をすべて同じ期限で放す
	db      *database
	workers sync.WaitGroup
	actors  []*Actor
	log     []string
}

// New は、db に SQL を送る前で止まる pool を作る。
func New(t *testing.T, db integrationtest.Database) *Race {
	t.Helper()
	ctx, cancel := context.WithTimeout(t.Context(), limit)
	r := &Race{t: t, ctx: ctx, db: open(t, ctx, db)}
	t.Cleanup(func() {
		cancel() // 止まっている操作を放し、DB の呼び出しも中断する
		r.workers.Wait()
		r.db.close(t)
		if t.Failed() {
			t.Logf("進めた順:\n  %s", strings.Join(r.log, "\n  "))
		}
	})
	return r
}

// Start は、操作を始め、最初の SQL の前で止める。名前は、始めた順に A、B、C とする。
func (r *Race) Start(operation Operation) *Actor {
	r.t.Helper()
	require.LessOrEqual(r.t, len(r.actors), r.db.connections()-1, "操作の数だけ接続が要る")
	a := &Actor{race: r, name: string(rune('A' + len(r.actors))), arrived: make(chan statement), ended: make(chan struct{}), err: errUnfinished}
	r.actors = append(r.actors, a)
	r.workers.Go(func() {
		defer close(a.ended)
		a.err = operation(context.WithValue(r.ctx, actorKey{}, a))
	})
	a.settle()
	return a
}

// blockers は、pid の接続を待たせている、この Race の操作を返す。
func (r *Race) blockers(pid uint32) []*Actor {
	r.t.Helper()
	pids, err := r.db.blocking(r.ctx, pid)
	require.NoError(r.t, err)
	var found []*Actor
	for _, a := range r.actors {
		for _, p := range pids {
			if a.pid == p && !a.Ended() {
				found = append(found, a)
			}
		}
	}
	return found
}

func (r *Race) record(format string, args ...any) {
	r.log = append(r.log, fmt.Sprintf(format, args...))
}

type actorKey struct{}

// statement は、送る直前の SQL である。send を閉じると送る。
type statement struct {
	sql  string
	pid  uint32
	send chan struct{}
}

// stop は、操作が SQL を送る直前に呼ばれ、テストが進めるまで戻らない。pid は、送る接続の PID である。
func stop(ctx context.Context, pid uint32, sql string) {
	a, ok := ctx.Value(actorKey{}).(*Actor)
	if !ok {
		return
	}
	s := statement{sql: sql, pid: pid, send: make(chan struct{})}
	// 中断から切り離した後始末も、Race の期限で放す。
	select {
	case a.arrived <- s:
	case <-a.race.ctx.Done():
		return
	}
	select {
	case <-s.send:
	case <-a.race.ctx.Done():
	}
}

// failed は、操作が送った SQL を DB が断った時に呼ばれる。code は SQLSTATE である。
func failed(ctx context.Context, code string) {
	if a, ok := ctx.Value(actorKey{}).(*Actor); ok {
		a.refusals = append(a.refusals, code) // 次に止まるか終わるまで、テストは読まない
	}
}
