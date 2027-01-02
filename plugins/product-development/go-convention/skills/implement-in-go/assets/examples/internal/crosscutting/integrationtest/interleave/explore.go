package interleave

import (
	"testing"

	"github.com/stretchr/testify/require"
)

// Order は、操作を進める順である。"AAB" なら、A の SQL を二つ、B の SQL を一つ、この順に送る。
// 続きは、いまの操作を止まるまで進め、止まったらほかの操作へ移る。
type Order struct {
	prefix string
	taken  string
	others []choice
	waited bool
}

// String は、実際に進めた順を返す。
func (o *Order) String() string { return o.taken }

type choice struct {
	prefix   string
	switches int
}

// Fixed は、一つの順だけを試す。Explore が見つけた失敗を、直す間に再現する時に使う。
// SQL の数で順を指すので、SQL を足すか減らすと別の順になる。回帰テストには、Explore か StopBefore を残す。
func Fixed(order string) *Order { return &Order{prefix: order} }

// Result は、総当たりで試した数である。
type Result struct {
	Orders int // 試した順の数
	Waited int // そのうち、ロック待ちが起きた順の数
}

// Explore は、切り替えが switches 回以下の順を、すべて一度ずつ試す。切り替えとは、進められる操作を途中で止めて、ほかの操作へ移ることである。
// round は、順ごとに新しい DB を用意し、Follow で操作を進めて、結果が決まりに合うかを確かめる。
func Explore(t *testing.T, switches int, round func(t *testing.T, order *Order)) Result {
	t.Helper()
	var result Result
	for pending := []choice{{}}; len(pending) > 0; {
		next := pending[len(pending)-1]
		pending = pending[:len(pending)-1]
		order := &Order{prefix: next.prefix}
		passed := t.Run("順"+next.prefix, func(t *testing.T) { // 前の順の結果から次の順を決めるので、並列にしない
			t.Cleanup(func() {
				if t.Failed() {
					t.Logf("この順だけを試すには interleave.Fixed(%q) を使う", order.taken)
				}
			})
			round(t, order)
		})
		if !passed {
			t.FailNow()
		}
		result.Orders++
		if order.waited {
			result.Waited++
		}
		for _, other := range order.others {
			if other.switches += next.switches; other.switches <= switches {
				pending = append(pending, other)
			}
		}
	}
	require.Greater(t, result.Orders, 1, "順を一つしか試していない")
	t.Logf("%d 通りの順を試し、%d 通りでロック待ちが起きた", result.Orders, result.Waited)
	return result
}

// Follow は、操作を始め、order の順に最後まで進め、渡した順に答えを返す。操作の中で SQL を並行に送るものは扱わない。
func (r *Race) Follow(order *Order, operations ...Operation) []error {
	r.t.Helper()
	for _, operation := range operations {
		r.Start(operation)
	}
	return r.finish(order)
}

// FinishAll は、始めた操作をすべて終わりまで進め、始めた順に答えを返す。待ち合った操作は、DB がデッドロックを解くのを待つ。
func (r *Race) FinishAll() []error {
	r.t.Helper()
	return r.finish(&Order{})
}

// Refusals は、終わった操作の SQL を、DB が断った理由（SQLSTATE）を返す。リトライで隠れた 40001 や 40P01 を確かめる。
func (r *Race) Refusals() []string {
	r.t.Helper()
	var all []string
	for _, a := range r.actors {
		require.True(r.t, a.Ended(), "%s は終わっていない", a.name)
		all = append(all, a.refusals...)
	}
	return all
}

func (r *Race) finish(order *Order) []error {
	r.t.Helper()
	current := -1
	for step := 0; ; step++ {
		ready := r.ready()
		if len(ready) == 0 {
			break
		}
		chosen := ready[0]
		kept := false // いまの操作を続けられるか
		for _, i := range ready {
			if i == current {
				chosen, kept = i, true
			}
		}
		if step < len(order.prefix) {
			chosen = int(order.prefix[step] - 'A')
			require.Contains(r.t, ready, chosen, "%s の %d 番目を進められない。操作か SQL が変わった", order.prefix, step+1)
		} else {
			for _, i := range ready {
				if i == chosen {
					continue
				}
				other := choice{prefix: order.taken + r.actors[i].name}
				if kept {
					other.switches = 1
				}
				order.others = append(order.others, other)
			}
		}
		order.taken += r.actors[chosen].name
		r.actors[chosen].step()
		order.waited = order.waited || len(r.actors[chosen].waits) > 0
		current = chosen
	}
	require.LessOrEqual(r.t, len(order.prefix), len(order.taken), "%s の途中で、すべての操作が終わった", order.prefix)
	answers := make([]error, len(r.actors))
	for i, a := range r.actors {
		answers[i] = a.err
	}
	return answers
}

// ready は、SQL を送れる操作を返す。
// 一巡の間にだれかが動いたか、操作どうしが待ち合っていれば、すべてが落ち着くまで見直す。途中の状態で選ぶと、試す順が時間で変わる。
func (r *Race) ready() []int {
	r.t.Helper()
	for {
		require.NoError(r.t, r.ctx.Err(), "操作が待ち合ったまま進まない")
		var ready []int
		moved := false
		for i, a := range r.actors {
			if a.next == nil && !a.Ended() {
				a.settle() // 待たせていた操作が終わっていれば、動き出す
				moved = moved || a.next != nil || a.Ended()
			}
			if a.next != nil {
				ready = append(ready, i)
			}
		}
		if !moved && !r.cyclic() {
			return ready
		}
	}
}

// cyclic は、操作どうしが待ち合っているかを返す。DB がデッドロックを解くまで続く。
func (r *Race) cyclic() bool {
	free := map[*Actor]bool{} // 進められるか、終わったか、そういう操作だけを待っている
	for range r.actors {
		for _, a := range r.actors {
			waitsForFree := len(a.waits) > 0
			for _, holder := range a.waits {
				waitsForFree = waitsForFree && free[holder]
			}
			free[a] = a.next != nil || a.Ended() || waitsForFree
		}
	}
	for _, a := range r.actors {
		if !free[a] {
			return true
		}
	}
	return false
}
