package interleave

import (
	"regexp"
	"strings"
	"time"

	"github.com/stretchr/testify/require"
)

// Actor は、進めている操作の一つである。
type Actor struct {
	race    *Race
	name    string
	arrived chan statement
	ended   chan struct{}
	err     error // ended を閉じた後に読む

	refusals []string // DB が断った SQLSTATE。止まっているか、終わった後に読む

	next  *statement // 送る直前の SQL。無ければ、ロックを待っているか、終わった
	pid   uint32
	waits []*Actor // この操作を待たせている操作
}

var (
	comment = regexp.MustCompile(`(?m)^\s*--.*$`)
	commit  = regexp.MustCompile(`(?i)(^|;)\s*commit\s*;?\s*$`)
)

// StopBefore は、part を含む SQL を送る直前まで進める。空白の違いは見ない。
func (a *Actor) StopBefore(part string) {
	a.race.t.Helper()
	a.stopAt(part, func(sql string) bool { return strings.Contains(title(sql), title(part)) })
}

// StopAfter は、part を含む SQL の結果を受け取り、次の SQL を送る直前まで進める。
func (a *Actor) StopAfter(part string) {
	a.race.t.Helper()
	a.StopBefore(part)
	a.step()
	require.NotNil(a.race.t, a.next, "%s が %q の後で止まらない。待っている相手は %q", a.name, part, names(a.waits))
}

// StopBeforeCommit は、コミットを送る直前まで進める。書いた行は、まだほかの操作から見えない。
func (a *Actor) StopBeforeCommit() {
	a.race.t.Helper()
	a.stopAt("コミット", commit.MatchString)
}

func (a *Actor) stopAt(want string, match func(sql string) bool) {
	a.race.t.Helper()
	for a.settle(); a.next == nil || !match(a.next.sql); a.step() {
		require.False(a.race.t, a.Ended(), "%s が %q に届かずに終わった: %v", a.name, want, a.answer())
		require.Empty(a.race.t, a.waits, "%s が %q に届く前に %s を待っている", a.name, want, names(a.waits))
	}
}

// answer は、操作の答えを返す。まだ終わっていなければ nil である。
func (a *Actor) answer() error {
	if !a.Ended() {
		return nil
	}
	return a.err
}

// WaitsFor は、holder のロックを待つまで進める。待たずに終われば、テストを失敗にする。
// 見るのは直接の相手だけである。同じ行を三つ目が待つ時は、二つ目が相手になる。
func (a *Actor) WaitsFor(holder *Actor) {
	a.race.t.Helper()
	for a.settle(); len(a.waits) == 0; a.step() {
		require.False(a.race.t, a.Ended(), "%s が %s を待たずに終わった: %v", a.name, holder.name, a.answer())
	}
	require.Contains(a.race.t, a.waits, holder, "%s が待っている相手は %s である", a.name, names(a.waits))
}

// Finish は、終わりまで進め、操作の答えを返す。ほかの操作を待ったままなら、テストを失敗にする。
func (a *Actor) Finish() error {
	a.race.t.Helper()
	for a.settle(); !a.Ended(); a.step() {
		require.Empty(a.race.t, a.waits, "%s は %s を待っていて、終われない", a.name, names(a.waits))
	}
	return a.err
}

// Disconnect は、送る前で止まっている操作の接続を切る。続く Finish が、切れた後の答えを返す。
func (a *Actor) Disconnect() {
	a.race.t.Helper()
	require.NotNil(a.race.t, a.next, "%s は、送る前で止まっていない", a.name)
	closed, err := a.race.db.terminate(a.race.ctx, a.pid)
	require.NoError(a.race.t, err)
	require.True(a.race.t, closed, "%s の接続が切れない", a.name)
}

// Ended は、操作が終わったかを返す。
func (a *Actor) Ended() bool {
	select {
	case <-a.ended:
		return true
	default:
		return false
	}
}

// step は、SQL を一つ送り、次の SQL の前、ロック待ち、終わりのどれかになるまで待つ。
func (a *Actor) step() {
	a.race.t.Helper()
	s := a.next
	a.next = nil
	a.race.record("%s: %s", a.name, title(s.sql))
	close(s.send)
	a.settle()
}

// settle は、操作が自分では進めなくなるまで待つ。
func (a *Actor) settle() {
	a.race.t.Helper()
	if a.next != nil || a.Ended() {
		return
	}
	poll := time.NewTicker(time.Millisecond)
	defer poll.Stop()
	for a.next == nil {
		select {
		case s := <-a.arrived:
			for _, other := range a.race.actors {
				if other.pid == s.pid {
					other.pid = 0 // 返した接続を、この操作が使い始めた
				}
			}
			a.next, a.pid, a.waits = &s, s.pid, nil
			return
		case <-a.ended:
			a.waits = nil
			a.race.record("%s: 終わり（%v）", a.name, a.err)
			return
		case <-a.race.ctx.Done():
			require.FailNow(a.race.t, "時間切れ", "%s が、次の SQL にもロック待ちにも終わりにも届かない", a.name)
		case <-poll.C:
			if a.pid == 0 {
				continue
			}
			if waits := a.race.blockers(a.pid); len(waits) > 0 {
				if len(a.waits) == 0 {
					a.race.record("%s: %s を待つ", a.name, names(waits))
				}
				a.waits = waits
				return
			}
		}
	}
}

func names(actors []*Actor) string {
	var all []string
	for _, a := range actors {
		all = append(all, a.name)
	}
	return strings.Join(all, "、")
}

// title は、SQL から注釈と余分な空白を除く。
func title(sql string) string {
	return strings.Join(strings.Fields(comment.ReplaceAllString(sql, "")), " ")
}
