// データベースが切り替わり、先の時計が遅れていても、受け付けた時刻が、受け付けた順と食い違わないか。
// 設計の参照先 [部屋をロックして空きを確かめる](../機能/予約の受付と成立.md#部屋をロックして空きを確かめる)
// 確かめる決まりと、性質の名前：
//   主系の切替でも受付時刻と確定順をそろえる  timesInOrder、notAhead
//
//   timesInOrder  一つの部屋で、番号の順に見ると、受け付けた時刻が前に戻らない。戻ると、期限切れにした後の求めが、期限の前に受け付けたことになる。
//   notAhead      受け付けた時刻が、本当の時刻より先にならない。
//
// 求めは、届いた一歩と、部屋の行をロックして確定する一歩に分け、二つまで重なる。切り替わった先の時計は、0から2だけ遅れている。
// 切り替えは二度まで。遅れた時計は、同じ速さで進む。
// 捨てたもの：求めの中身。時計が進みすぎている場合は、試していない。
//
//   quint verify "切り替えの後の受け付けた時刻.qnt" --backend=tlc --invariants timesInOrder notAhead
//   quint test "切り替えの後の受け付けた時刻.qnt"
module clock_after_failover {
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
  action step = {
    nondet p = BOTH.oneOf()
    nondet d = 0.to(2).oneOf()
    any { others(p, d), commit(p) }
  }

  val timesInOrder = times.indices().forall(i => i > 0 implies times[i - 1] <= times[i])
  val notAhead = times.indices().forall(i => times[i] <= now)

  // 前件に届く例
  // 遅れた時計に切り替わる。最後に受け付けた時刻に合わせる。
  run behindTest = init.then(arrive(1)).then(commit(1)).then(switchTo(2)).then(arrive(1)).then(commit(1)).expect(times == List(2, 2))
  // 先に届いた求めが、後からロックを得る。
  run waitedForLockTest = init.then(arrive(1)).then(tick).then(arrive(2)).then(commit(2)).then(commit(1)).expect(times == List(3, 3))
  // 時間がたてば、遅れた時計が、最後の時刻を追い越す。
  run catchesUpTest = init.then(arrive(1)).then(commit(1)).then(switchTo(1)).then(tick).then(tick).then(arrive(1)).then(commit(1)).expect(times == List(2, 3))
}
