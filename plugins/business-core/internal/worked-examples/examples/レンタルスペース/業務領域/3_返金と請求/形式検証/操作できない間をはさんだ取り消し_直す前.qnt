// 操作できない間をはさんで取り消すとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「操作できない間をはさんだ取り消し.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module blocked_cancel_before {
  type Gap = { from: int, to: int }  // to が OPEN なら、まだ続いている

  pure val LAST = 11                 // 探索のための上限
  pure val GRACE = 3                 // 再び操作できるようになってからの1時間
  pure val OPEN = 99
  pure def smaller(a: int, b: int): int = if (a < b) a else b

  var now: int
  var jump: int                      // 率が30%から50%に上がる時刻
  var outages: Set[Gap]              // 運営が残した、受け付けが止まっていた間
  var waits: Set[Gap]                // 運営が残した、代金の答えを待っていた間
  var stuckAt: int                   // 本人が操作できなくなった時刻。-1 は、いま操作できる（検査のためだけに持つ）
  var stuck: Set[Gap]                // 本人が実際に操作できなかった間（検査のためだけに持つ）
  var guestRate: int                 // 借りる人が払う率。-1 は、まだ取り消していない
  var hostRate: int                  // 貸す人が受け取る率

  def rate(t: int): int = if (t < jump) 30 else 50
  def isOpen(s: Set[Gap]): bool = s.exists(g => g.to == OPEN)
  def close(s: Set[Gap]): Set[Gap] = s.map(g => if (g.to == OPEN) { from: g.from, to: now } else g)
  val canAct = not(isOpen(outages)) and not(isOpen(waits))

  // 重なる間をたどり、一続きの間の始まりを求める。
  pure def firstOf(gs: Set[Gap], g: Gap): Gap = gs.fold(g, (acc, x) => if (x.from < acc.to and acc.from < x.to) { from: smaller(acc.from, x.from), to: acc.to } else acc)
  pure def headOf(gs: Set[Gap], g: Gap): int = firstOf(gs, firstOf(gs, firstOf(gs, g))).from
  // t から end までのうち、操作できた時間だけを数える。
  pure def usable(gs: Set[Gap], t: int, end: int): int = t.to(end - 1).filter(i => not(gs.exists(x => x.from <= i and i < x.to))).size()
  // paused なら、1時間は、操作できない間は進まない。
  def recentBy(gs: Set[Gap], paused: bool): Set[Gap] = gs.filter(g => g.to != OPEN and (if (paused) usable(gs, g.to, now) else now - g.to) <= GRACE)
  def recent(gs: Set[Gap]): Set[Gap] = recentBy(gs, true)

  // 記録から率を決める。当てられる率のうち、いちばん低いものを採る。
  def ruleRate(gs: Set[Gap], joined: bool): int = ruleRateBy(gs, joined, true)
  def ruleRateBy(gs: Set[Gap], joined: bool, paused: bool): int =
    recentBy(gs, paused).fold(rate(now), (acc, g) => smaller(acc, rate(if (joined) headOf(gs, g) else g.from)))

  action init = all {
    now' = 0, nondet j = 1.to(LAST).oneOf() jump' = j,
    outages' = Set(), waits' = Set(), stuckAt' = -1, stuck' = Set(), guestRate' = -1, hostRate' = -1,
  }
  action same = all { jump' = jump, guestRate' = guestRate, hostRate' = hostRate }
  // 一つの出来事ごとに、時刻が一つ進む。
  action begin(newOutages: Set[Gap], newWaits: Set[Gap]): bool = all {
    outages' = newOutages, waits' = newWaits, stuck' = stuck,
    stuckAt' = if (canAct) now else stuckAt,
  }
  action finish(newOutages: Set[Gap], newWaits: Set[Gap]): bool = all {
    outages' = newOutages, waits' = newWaits,
    if (isOpen(newOutages) or isOpen(newWaits)) all { stuckAt' = stuckAt, stuck' = stuck }
    else all { stuckAt' = -1, stuck' = stuck.union(Set({ from: stuckAt, to: now })) },
  }
  action stop = all { not(isOpen(outages)), outages.size() < 2, begin(outages.union(Set({ from: now, to: OPEN })), waits) }
  action resume = all { isOpen(outages), finish(close(outages), waits) }
  // 代金を待ち始めるのは、受け付けが動いている時だけである。
  action askPayment = all { canAct, waits.size() < 2, begin(outages, waits.union(Set({ from: now, to: OPEN }))) }
  action answer = all { isOpen(waits), finish(outages, close(waits)) }
  action idle = all { outages' = outages, waits' = waits, stuckAt' = stuckAt, stuck' = stuck }
  action cancelAs(charged: int, received: int): bool = all {
    canAct, idle, jump' = jump, guestRate' = charged, hostRate' = received,
  }
  action cancel(charged: int): bool = cancelAs(charged, rate(now))
  action stepWith(charged: int): bool = stepAs(charged, rate(now))
  action stepAs(charged: int, received: int): bool = any {
    all { guestRate < 0, now < LAST, now' = now + 1, any {
      all { any { stop, resume, askPayment, answer, idle }, same },
      cancelAs(charged, received),
    } },
    all { now' = now, idle, same },
  }

  // 取り消した時刻は now - 1 である。取り消した後は、時刻は進まない。
  val at = now - 1
  val lately = stuck.filter(g => usable(stuck, g.to, at) <= GRACE)
  // 操作できなかった人は、操作できなくなった時刻の率より高い率を負わない。
  val noExtraCharge = guestRate >= 0 implies lately.forall(g => guestRate <= rate(g.from))
  // 操作できない間に関わりが無ければ、受け付けた時刻の率になる。率が下がるのは、操作できなくなった時刻の分だけである。
  val noEscape = guestRate >= 0 implies (guestRate == rate(at) or lately.exists(g => guestRate == rate(g.from)))
  // 貸す人が受け取る率は、いつも受け付けた時刻の率である。
  val hostUnchanged = guestRate >= 0 implies hostRate == rate(at)

  action step = stepAsAgreed
  action stepAsAgreed = stepWith(ruleRate(outages.union(waits), true))

  // 代金の答えを待つ間には、受け付けた時刻の率を当てる。
  action stepOutageOnly = stepWith(ruleRate(outages, true))
  // 1時間を、また操作できなくなった間も進める。
  action stepClockRuns = stepWith(ruleRateBy(outages.union(waits), true, false))
  // 重なった二つの間を、別々に数える。
  action stepSeparate = stepWith(ruleRate(outages.union(waits), false))
  // 1時間を過ぎても、操作できなくなった時刻の率を当てる。
  action stepNoLimit = stepWith(outages.union(waits).fold(rate(now), (acc, g) => smaller(acc, rate(g.from))))
  // 続けて操作できなくなった時に、いちばん新しい間だけを見る。
  def newest(gs: Set[Gap]): Set[Gap] = gs.filter(g => gs.forall(x => x.to <= g.to))
  action stepNewestOnly = stepWith(newest(recent(outages.union(waits))).fold(rate(now), (acc, g) => smaller(acc, rate(headOf(outages.union(waits), g)))))
  // 貸す人が受け取る額にも、借りる人と同じ率を当てる。
  action stepHostToo = stepAs(ruleRate(outages.union(waits), true), ruleRate(outages.union(waits), true))
}
