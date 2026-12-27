// 受け付けの停止か、代金の答え待ちで取り消せなかった人が、待たされたせいで高い取消料を負わないか。
// 確かめる決まりと、性質の名前：
//   負担額と売上の業務知識「操作できない間があった人には、操作できなくなった時刻の率を当てる」、BDD-REFUND-AND-CHARGE-057、BDD-REFUND-AND-CHARGE-067、BDD-REFUND-AND-CHARGE-080  noExtraCharge
//   同じ決まり、BDD-REFUND-AND-CHARGE-058  noEscape、hostUnchanged
//
// 捨てたもの：金額、変更の中身、利用時間の始まり。20分を一歩とし、率は30%から50%へ一度だけ上がる。
//
//   quint verify "操作できない間をはさんだ取り消し.qnt" --backend=tlc --invariants noExtraCharge noEscape hostUnchanged
//   quint test "操作できない間をはさんだ取り消し.qnt"
module blocked_cancel {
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

  action step = stepWith(ruleRate(outages.union(waits), true))

  // 前件に届く例
  action tick(a: bool): bool = all { now' = now + 1, a, same }
  action startAt(j: int): bool = all {
    now' = 0, jump' = j, outages' = Set(), waits' = Set(), stuckAt' = -1, stuck' = Set(), guestRate' = -1, hostRate' = -1,
  }
  action cancelNow = all { now' = now + 1, cancel(ruleRate(outages.union(waits), true)) }

  // 代金の答えを待つ間に率が上がっても、30%で取り消せる。貸す人は50%を受け取る。
  run waitThenCancelTest = startAt(1).then(tick(askPayment)).then(tick(idle)).then(tick(answer)).then(cancelNow)
    .expect(guestRate == 30 and hostRate == 50)
  // 答えを待つ間に受け付けが止まり、答えが先に届く。待ち始めた時刻まで戻る。
  run overlapTest = startAt(1).then(tick(askPayment)).then(tick(stop)).then(tick(answer)).then(tick(idle)).then(tick(idle)).then(tick(resume)).then(cancelNow)
    .expect(guestRate == 30 and hostRate == 50)
  // BDD-REFUND-AND-CHARGE-080：1時間のうちにまた止まる。止まっている間は1時間が進まず、残りの間は、初めの率で取り消せる。
  run stoppedAgainTest = startAt(1).then(tick(stop)).then(tick(resume)).then(tick(stop)).then(tick(idle)).then(tick(idle)).then(tick(idle)).then(tick(resume)).then(cancelNow)
    .expect(guestRate == 30 and hostRate == 50)
  // 1時間を過ぎて取り消すと、受け付けた時刻の率になる。
  run tooLateTest = startAt(1).then(tick(stop)).then(tick(resume)).then(tick(idle)).then(tick(idle)).then(tick(idle)).then(cancelNow)
    .expect(guestRate == 50 and hostRate == 50)
}
