// 本部のシステムと通信できない三つの入口が、同じ一つの権利で人を入れ、後で記録を合わせる。
// 決まり：オフライン入場の記録の業務連携の「業務領域間で満たす不変条件」。
//
// 写さないもの：来場者、認証手段、時刻、退場、ほかの権利。
// どの記録を使い終えたとするかは、回数に響かないので、どれでも選べることにした。
// 入口は互いの変数を読まない。朝に受け取った名簿の残りと、自分が入れた回数だけで決める。
//
//   usedWithinIssued      使い終えた回数が、発行した回数を超えない
//   everyEntryCounted     入れた回数 ＝ 使い終えた ＋ まだ決めていない（届いていない、締めていない） ＋ 超えた ＋ 別の人が入った
//   excessOnlyWhenOver    超えた入場があるのは、発行した回数をすべて使い終えた時だけである
//   otherNeverUsed        別の人だったと決めた入場を、使い終えたとしない
//   settles               まだ決めていない回数が、いつか0になり、そのまま変わらない
module offline_admission {
  type Swap = { by: (str, int), about: (str, int) }   // by が持ち主の入場、about が別の人の入場
  type Entry = (str, int)   // 入口の名前と、通し番号
  pure val GATES: Set[str] = Set("down", "up", "third")   // 川下口、川上口と、催しが増やした三つめ
  pure val ENTRIES: Set[Entry] = tuples(GATES, Set(1, 2, 3))

  var issued: int             // 発行した回数。オフライン入場の権利は一日だけに使えるので、朝の名簿の残りも、これと同じである
  // 入口の側
  var open: bool
  var admitted: str -> int    // 入口ごとに、入れた回数
  var swaps: Set[Swap]        // 先の入場は別の人だったと窓口係が決めて、持ち主を入れたこと。決定は、持ち主の入場の記録と一緒に届く
  // 届く途中と、集計の側
  var onTheWay: Set[Entry]
  var arrived: Set[Entry]     // 届いたが、まだ締めていない
  var closed: bool
  var used: Set[Entry]        // 使い終えた
  var excess: Set[Entry]      // 超えた
  var other: Set[Entry]       // 別の人が入った

  action init = {
    nondet n = Set(1, 2).oneOf()
    initWith(n)
  }
  action initWith(n: int): bool = all {
    issued' = n, open' = true, admitted' = GATES.mapBy(_ => 0), closed' = false,
    onTheWay' = Set(), arrived' = Set(), used' = Set(), excess' = Set(), other' = Set(), swaps' = Set(),
  }
  action keepGates = all { issued' = issued, open' = open, admitted' = admitted, swaps' = swaps }
  action keepCount = all { arrived' = arrived, closed' = closed, used' = used, excess' = excess, other' = other }

  // 入口の側。名簿の残りと、この入口が入れた回数だけを見る。
  action admit(g: str): bool = all {
    open, admitted.get(g) - swaps.filter(s => s.by._1 == g).size() < issued,
    admitted' = admitted.setBy(g, n => n + 1),
    onTheWay' = onTheWay.union(Set((g, admitted.get(g) + 1))),
    issued' = issued, open' = open, swaps' = swaps, keepCount,
  }
  // 窓口係が、先の入場 k は別の人だったと決めて、持ち主を入れる。決定は、一件までとした。
  action admitAfterOther(g: str, k: int): bool = all {
    open, swaps == Set(), 1 <= k, k <= admitted.get(g),
    admitted' = admitted.setBy(g, n => n + 1),
    onTheWay' = onTheWay.union(Set((g, admitted.get(g) + 1))),
    swaps' = Set({ by: (g, admitted.get(g) + 1), about: (g, k) }),
    issued' = issued, open' = open, keepCount,
  }
  action closeGates = all { open, open' = false, issued' = issued, admitted' = admitted, swaps' = swaps, onTheWay' = onTheWay, keepCount }
  action same = all { keepGates, onTheWay' = onTheWay, keepCount }

  // 集計の側。届いた記録の中で、別の人だったと決めてある入場。
  val received = arrived.union(used).union(excess).union(other)
  def toldOther(s: Set[Entry]): Set[Entry] = s.filter(f => swaps.exists(w => w.about == f and s.contains(w.by)))
  // 数え方。別の人だったと決めた入場を外し、先に使い終えたとした入場は動かさず、空いている回数に、残りの入場を当てる。
  action countAll(s: Set[Entry]): bool = {
    val o = toldOther(s)
    val kept = used.exclude(o)
    val waiting = s.exclude(o).exclude(kept)
    val room = issued - kept.size()
    nondet more = waiting.powerset().filter(m => m.size() == (if (waiting.size() < room) waiting.size() else room)).oneOf()
    all { arrived' = Set(), used' = kept.union(more), excess' = waiting.exclude(more), other' = o }
  }
  // 締めるまでは、届いた記録を置くだけである。期限に締めた後に届けば、同じ数え方で足す。
  action receive(e: Entry): bool = all {
    onTheWay.contains(e), onTheWay' = onTheWay.exclude(Set(e)), keepGates, closed' = closed,
    if (closed) countAll(received.union(Set(e)))
    else all { arrived' = arrived.union(Set(e)), used' = used, excess' = excess, other' = other },
  }
  // 同じ入口の同じ番号が、もう一度届く。何も変えない。
  action receiveAgain(e: Entry): bool = all { received.contains(e), same }
  // 閉場の後に締める。記録がそろわないまま、期限になって締めることもある。
  action settleDay = all { not(open), not(closed), closed' = true, keepGates, onTheWay' = onTheWay, countAll(received) }

  action receiveAny = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receive(e) }
  action step = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    nondet k = Set(1, 2).oneOf()
    any { admit(g), admitAfterOther(g, k), closeGates, receiveAny, receiveAgain(e), settleDay, same }
  }

  // 安全性
  val usedWithinIssued = used.size() <= issued
  // 保存。左は入口の側が、右は集計の側と届く途中が持つ。
  val everyEntryCounted = GATES.fold(0, (sum, g) => sum + admitted.get(g)) == used.size() + (onTheWay.size() + arrived.size()) + excess.size() + other.size()
  // 残りのある権利の入場を、超えたとはしない。
  val excessOnlyWhenOver = excess != Set() implies used.size() >= issued
  // 別の人だったと決めた入場を、使い終えたとはしない。
  val otherNeverUsed = closed implies used.intersect(toldOther(received)) == Set()

  // 収束。前提は三つである。
  //   前提1 いつか閉場する。
  //   前提2 届く途中の記録は、いつか届く。翌日の正午までに端末を運ぶことが支える。
  //   前提3 閉場した日は、いつか締める。記録がそろうか、三日後の17時になることが支える。
  val settled = onTheWay == Set() and arrived == Set()
  temporal gatesClose = weakFair(closeGates, open)
  temporal recordsArrive = weakFair(receiveAny, (onTheWay, arrived, used, excess, other))
  temporal daysAreSettled = weakFair(settleDay, closed)
  temporal settles = (gatesClose and recordsArrive and daysAreSettled) implies eventually(always(settled))
  temporal settlesWithoutClosing = (recordsArrive and daysAreSettled) implies eventually(always(settled))
  temporal settlesWithoutCarrying = (gatesClose and daysAreSettled) implies eventually(always(settled))
  temporal settlesWithoutSettling = (gatesClose and recordsArrive) implies eventually(always(settled))
  // settles が空でないことを確かめる。前提がすべて成り立つと、超えた入場は生まれない、という誤った主張である。
  temporal neverExcess = (gatesClose and recordsArrive and daysAreSettled) implies always(excess == Set())

  // 前件に届く例
  // BDD-OFFLINE-ADMISSION-001：長瀬が、1回の権利で、二つの入口から入る。一件は使い終え、一件は超える。
  run oneRightTwoGatesTest =
    initWith(1).then(admit("down")).then(admit("up")).then(closeGates).then(receive(("up", 1))).then(receive(("down", 1))).then(settleDay)
      .expect(used.size() == 1 and excess.size() == 1 and settled)
  // 残りのある権利なら、二つの入口から入っても、どちらも使い終えたになる。
  run enoughUsesLeftTest =
    initWith(2).then(admit("down")).then(admit("up")).then(closeGates).then(receive(("down", 1))).then(receive(("up", 1))).then(settleDay)
      .expect(used.size() == 2 and settled)
  // 期限に締めた後で、見つかった端末の記録が届く。
  run foundLateTest =
    initWith(1).then(admit("down")).then(admit("up")).then(closeGates).then(receive(("down", 1))).then(settleDay).then(receive(("up", 1)))
      .expect(used == Set(("down", 1)) and excess == Set(("up", 1)))
  // BDD-OFFLINE-ADMISSION-004：記録がそろわないまま、期限に締める。届いた記録だけで数える。
  run missingAtDeadlineTest =
    initWith(1).then(admit("down")).then(admit("up")).then(admit("third")).then(closeGates).then(receive(("down", 1))).then(receive(("up", 1))).then(settleDay)
      .expect(used.size() == 1 and excess.size() == 1 and onTheWay == Set(("third", 1)))
  // 三つの入口が、1回の権利で一人ずつ入れる。二件が、発行した回数を超える。
  run threeGatesTest =
    initWith(1).then(admit("down")).then(admit("up")).then(admit("third")).then(closeGates)
      .then(receive(("third", 1))).then(receive(("up", 1))).then(receive(("down", 1))).then(settleDay)
      .expect(used.size() == 1 and excess.size() == 2)
  // 期限に締めた後、残りの記録が届く。残りがあるので、使い終えたになる。
  run foundLateWithUsesLeftTest =
    initWith(2).then(admit("down")).then(admit("up")).then(closeGates).then(receive(("down", 1))).then(settleDay).then(receive(("up", 1)))
      .expect(used.size() == 2 and excess == Set() and settled)
  // 同じ記録が、もう一度届く。
  run arrivesAgainTest =
    initWith(1).then(admit("down")).then(receive(("down", 1))).then(receiveAgain(("down", 1))).expect(arrived.size() == 1)
  // 使い終えたと決めた記録が、締めた後にもう一度届いても、超えた入場は増えない。
  run arrivesAgainAfterSettlingTest =
    initWith(1).then(admit("down")).then(closeGates).then(receive(("down", 1))).then(settleDay).then(receiveAgain(("down", 1)))
      .expect(used == Set(("down", 1)) and excess == Set())
  // 川下口で別の人が先に入り、窓口係がそう決めて、持ち主を入れる。使い終えたのは、持ち主の入場である。
  run otherThenHolderTest =
    initWith(1).then(admit("down")).then(admitAfterOther("down", 1)).then(closeGates).then(receive(("down", 1))).then(receive(("down", 2))).then(settleDay)
      .expect(other == Set(("down", 1)) and used == Set(("down", 2)) and excess == Set())
  // 決定を持つ記録が、期限に締めた後に届く。
  run otherToldLateTest =
    initWith(1).then(admit("down")).then(admitAfterOther("down", 1)).then(closeGates).then(receive(("down", 1))).then(settleDay).expect(used == Set(("down", 1)))
      .then(receive(("down", 2))).expect(other == Set(("down", 1)) and used == Set(("down", 2)) and settled)
}
