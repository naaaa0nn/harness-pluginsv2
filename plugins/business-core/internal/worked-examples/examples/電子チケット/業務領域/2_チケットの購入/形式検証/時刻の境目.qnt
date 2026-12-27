// 買えると読んだ後に、21時か7時がちょうど来ても、2枚を売らず、売り終えた券を売らないか。
// 決まり：チケットの購入の業務知識の「有効期間」。どちらの時刻も、ちょうどその時刻から後を、過ぎたものとする。
//
//   lateSingle            21時ちょうどから後に売れた求めは、1枚で、本人はその種類をほかに持たない
//   nothingSoldAfterClose 7時ちょうどから後に売れた求めは無い
//   soldBefore            21時より前と、21時から7時より前には、買える求めを断らない
//
// 時刻は、21時の前（0）、21時ちょうど（1）、その後（2）、7時ちょうど（3）、その後（4）の五つに分ける。
// 本人は一人、一人の上限は2枚、求めは二つまでで、1枚か2枚である。定員の重なりは写さない。購入の重なり.qnt で調べる。
//
//   quint verify "時刻の境目.qnt" --backend=tlc --invariants lateSingle nothingSoldAfterClose soldBefore → 違反なし
//   quint test "時刻の境目.qnt"
module exact_times {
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
  action confirm(i: int): bool = {
    val n = asked.get(i)
    val ok = mayBuy(n, clock >= 1, clock >= 3)
    all {
      n > 0, asked' = asked.set(i, 0), clock' = clock, held' = if (ok) held + n else held,
      lateMany' = (lateMany or (ok and clock >= 1 and held + n > 1)), afterClose' = (afterClose or (ok and clock >= 3)),
      needless' = (needless or (not(ok) and mayBuy(n, clock >= 1, clock >= 3))),
    }
  }
  action timePasses = all { clock < 4, clock' = clock + 1, held' = held, asked' = asked, lateMany' = lateMany, afterClose' = afterClose, needless' = needless }
  action stutter = all { clock' = clock, held' = held, asked' = asked, lateMany' = lateMany, afterClose' = afterClose, needless' = needless }
  action step = {
    nondet i = REQUESTS.oneOf()
    nondet n = Set(1, 2).oneOf()
    any { read(i, n), confirm(i), timePasses, stutter }
  }

  val lateSingle = not(lateMany)
  val nothingSoldAfterClose = not(afterClose)
  val soldBefore = not(needless)

  // 正常に終わった例：21時の前に2枚買う。
  run twoBeforeTest = init.then(read(1, 2)).then(confirm(1)).expect(held == 2)
  // 場面に届いた例：2枚買えると読んだ後、21時ちょうどに確定する。売れない。
  run exactly21Test = init.then(read(1, 2)).then(timePasses).then(confirm(1)).expect(clock == 1 and held == 0)
  // 場面に届いた例：1枚買えると読んだ後、7時ちょうどに確定する。売れない。
  run exactly7Test = init.then(timePasses).then(read(1, 1)).then(timePasses).then(timePasses).then(confirm(1)).expect(clock == 3 and held == 0)
}
