// 切り替わった先の時計が遅れているとき、条件を一つずつ外すと何が起きるか。
// 設計の参照先 [部屋をロックして空きを確かめる](../機能/予約の受付と成立.md#部屋をロックして空きを確かめる)
// 性質、前提、捨てたものは「切り替えの後の受け付けた時刻.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module clock_after_failover_before {
  pure val LATEST: int = 6
  pure val BOTH: Set[int] = Set(1, 2)
  var now: int                 // 本当の時刻
  var behind: int              // いまの主系の時計の遅れ
  var switched: int
  var times: List[int]         // 番号の順の、受け付けた時刻
  var arrivedAt: int -> int    // 届いた時の主系の時計。-1 は、処理していない

  action init = all { now' = 2, behind' = 0, switched' = 0, times' = List(), arrivedAt' = BOTH.mapBy(p => -1) }
  pure def larger(a: int, b: int): int = if (a > b) a else b
  def last: int = if (times.length() == 0) 0 else times[times.length() - 1]
  action arrive(p: int): bool = all { arrivedAt.get(p) < 0, arrivedAt' = arrivedAt.set(p, now - behind), now' = now, behind' = behind, switched' = switched, times' = times }
  action commitWith(p: int, t: int): bool = all {
    arrivedAt.get(p) >= 0, times.length() < 4, arrivedAt' = arrivedAt.set(p, -1), times' = times.append(t), now' = now, behind' = behind, switched' = switched,
  }
  // ロックを得た後に時計を読み、最後に受け付けた時刻より前なら、最後の時刻に合わせる。
  action commit(p: int): bool = commitWith(p, larger(now - behind, last))
  // 切り替わると、確定していない処理は消える。
  action switchTo(d: int): bool = all { switched < 2, switched' = switched + 1, behind' = d, arrivedAt' = BOTH.mapBy(p => -1), now' = now, times' = times }
  action tick = all { now < LATEST, now' = now + 1, behind' = behind, switched' = switched, times' = times, arrivedAt' = arrivedAt }
  action stutter = all { now' = now, behind' = behind, switched' = switched, times' = times, arrivedAt' = arrivedAt }
  action others(p: int, d: int): bool = any { arrive(p), switchTo(d), tick, stutter }
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet p = BOTH.oneOf()
    nondet d = 0.to(2).oneOf()
    any { others(p, d), commit(p) }
  }

  val timesInOrder = times.indices().forall(i => i > 0 implies times[i - 1] <= times[i])
  val notAhead = times.indices().forall(i => times[i] <= now)

  action allOf(commitOf: int => bool): bool = {
    nondet p = BOTH.oneOf()
    nondet d = 0.to(2).oneOf()
    any { others(p, d), commitOf(p) }
  }
  // 最後に受け付けた時刻と比べず、いまの時計のまま残す。
  action stepRawClock = allOf(p => commitWith(p, now - behind))
  // ロックを待つ前に読んだ時計を使う。
  action stepClockBeforeLock = allOf(p => commitWith(p, arrivedAt.get(p)))
  // 前の時刻と同じにせず、必ず1だけ進める。
  action stepAlwaysAdvance = allOf(p => commitWith(p, larger(now - behind, last + 1)))
}
