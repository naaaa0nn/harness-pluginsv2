// 時刻の境目.qnt の決まりを、一つずつ変える。w が、変えた決まりの名前である。asAgreed は、今の決まりと同じに動く。
// 状態と性質の意味は、時刻の境目.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module exact_times_before {
  pure val REQUESTS: Set[int] = Set(1, 2)
  var clock: int
  var held: int                  // 本人が持つ枚数
  var asked: int -> int          // 買えると読み終え、確定を待つ枚数。無ければ0
  var lateMany: bool             // 21時ちょうどから後に、2枚以上を持つことになる求めが売れた（検査のためだけに持つ）
  var afterClose: bool           // 7時ちょうどから後に売れた（検査のためだけに持つ）
  var needless: bool             // 買える求めを断った（検査のためだけに持つ）

  action init = all { clock' = 0, held' = 0, asked' = REQUESTS.mapBy(_ => 0), lateMany' = false, afterClose' = false, needless' = false }
  pure def maximum(late: bool, over: bool): int = if (over) 0 else if (late) 1 else 2
  def mayBuy(n: int, late: bool, over: bool): bool = held + n <= maximum(late, over)

  action read(i: int, n: int): bool = all { asked.get(i) == 0, mayBuy(n, clock >= 1, clock >= 3), asked' = asked.set(i, n), clock' = clock, held' = held, lateMany' = lateMany, afterClose' = afterClose, needless' = needless }
  // 確定する時の時刻と、持っている枚数で、判定し直す。
  action confirm(w: str, i: int): bool = {
    val n = asked.get(i)
    val ok = mayBuy(n, clock >= (if (w == "exact21Open") 2 else if (w == "early21") 0 else 1), clock >= (if (w == "exact7Open") 4 else 3))
    all {
      n > 0, asked' = asked.set(i, 0), clock' = clock, held' = if (ok) held + n else held,
      lateMany' = (lateMany or (ok and clock >= 1 and held + n > 1)), afterClose' = (afterClose or (ok and clock >= 3)),
      needless' = (needless or (not(ok) and mayBuy(n, clock >= 1, clock >= 3))),
    }
  }
  action timePasses = all { clock < 4, clock' = clock + 1, held' = held, asked' = asked, lateMany' = lateMany, afterClose' = afterClose, needless' = needless }
  action stutter = all { clock' = clock, held' = held, asked' = asked, lateMany' = lateMany, afterClose' = afterClose, needless' = needless }
  action plan(w: str): bool = {
    nondet i = REQUESTS.oneOf()
    nondet n = Set(1, 2).oneOf()
    any { read(i, n), confirm(w, i), timePasses, stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")              // 決まりを変えない。どの性質も通る
  action stepExact21Open = plan("exact21Open")        // 21時ちょうどには、まだ2枚買えるとする
  action stepExact7Open = plan("exact7Open")          // 7時ちょうどには、まだ売るとする
  action stepEarly21 = plan("early21")                // 21時の前から、1枚だけにする

  val lateSingle = not(lateMany)
  val nothingSoldAfterClose = not(afterClose)
  val soldBefore = not(needless)
}
