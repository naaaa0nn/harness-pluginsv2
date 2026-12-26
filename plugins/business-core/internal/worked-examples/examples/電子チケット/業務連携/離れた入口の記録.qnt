// 電波の届かない二つの入口が、同じ一枚の権利で人を入れ、後で記録を合わせる（直した後）。
// 確かめる決まり：離れた入口の記録の業務連携の「またいで満たす不変条件」。
//
// 捨てたもの：来場者、入れ方、時刻、ほかの権利。権利は一つで、発行した回数は1回か2回である。
// 入口は互いの変数を読まない。どちらも、朝に受け取った名簿の残りと、自分が入れた回数だけで決める。
//
// **二つの入口が同じ1回を使うことは、直した後も起きる。** 入ったことを、使い終えたことと分けた。
// 使い終えたかは、記録が届いた時に、権利の側だけが決める。
//
//   安全性 neverUsedTwice 使い終えた回数が、発行した回数を超えない
//   保存   everyEntryCounted 入れた回数 ＝ 使い終えた ＋ まだ届いていない ＋ 取り消しを待つ ＋ 取り消した
//   収束   settles        まだ届いていない回数と、取り消しを待つ回数が、いつか0になり、そのまま変わらない
//
//   quint verify "離れた入口の記録.qnt" --backend=tlc --invariants neverUsedTwice everyEntryCounted → 違反なし
//   quint verify "離れた入口の記録.qnt" --backend=tlc --temporal settles                           → 違反なし
//   quint verify "離れた入口の記録.qnt" --backend=tlc --temporal settlesWithoutCarrying            → 違反。端末を運ばなければ、記録が届かないまま残る
//   quint verify "離れた入口の記録.qnt" --backend=tlc --temporal settlesWithoutDeadline            → 違反。引き受ける人がいなければ、取り消しを待つ一件が残る
//   quint test "離れた入口の記録.qnt"                                                             → 前件に届く例
module offline_admission {
  type Entry = (str, int)   // 入口の名前と、通し番号
  pure val GATES: Set[str] = Set("down", "up")
  pure val ENTRIES: Set[Entry] = tuples(GATES, Set(1, 2))

  var issued: int             // 発行した回数。朝の名簿の残りも、これと同じである
  // 入口の側
  var open: bool
  var admitted: str -> int    // 入口ごとに、入れた回数
  // 届く途中と、権利の側
  var onTheWay: Set[Entry]
  var used: Set[Entry]
  var awaiting: Set[Entry]
  var cancelled: Set[Entry]

  action init = {
    nondet n = Set(1, 2).oneOf()
    initWith(n)
  }
  action initWith(n: int): bool = all {
    issued' = n, open' = true, admitted' = GATES.mapBy(_ => 0),
    onTheWay' = Set(), used' = Set(), awaiting' = Set(), cancelled' = Set(),
  }

  // 入口の側。名簿の残りと、この入口が入れた回数だけを見る。
  action admit(g: str): bool = all {
    open, admitted.get(g) < issued,
    admitted' = admitted.setBy(g, n => n + 1),
    onTheWay' = onTheWay.union(Set((g, admitted.get(g) + 1))),
    issued' = issued, open' = open, used' = used, awaiting' = awaiting, cancelled' = cancelled,
  }
  action closeGates = all {
    open, open' = false,
    issued' = issued, admitted' = admitted, onTheWay' = onTheWay, used' = used, awaiting' = awaiting, cancelled' = cancelled,
  }

  // 権利の側。残りがあれば使い終えた、無ければ取り消しを待つ。
  action receive(e: Entry): bool = all {
    onTheWay.contains(e), onTheWay' = onTheWay.exclude(Set(e)),
    used' = if (used.size() < issued) used.union(Set(e)) else used,
    awaiting' = if (used.size() < issued) awaiting else awaiting.union(Set(e)),
    issued' = issued, open' = open, admitted' = admitted, cancelled' = cancelled,
  }
  // 同じ入口の同じ番号が、もう一度届く。前の数え方のままにする。
  action receiveAgain(e: Entry): bool = all {
    used.union(awaiting).union(cancelled).contains(e), same,
  }
  action settleOne(e: Entry): bool = all {
    awaiting.contains(e), awaiting' = awaiting.exclude(Set(e)), cancelled' = cancelled.union(Set(e)),
    issued' = issued, open' = open, admitted' = admitted, onTheWay' = onTheWay, used' = used,
  }
  action same = all {
    issued' = issued, open' = open, admitted' = admitted,
    onTheWay' = onTheWay, used' = used, awaiting' = awaiting, cancelled' = cancelled,
  }

  action receiveAny = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receive(e) }
  action settleAny = all { awaiting != Set(), nondet e = awaiting.oneOf() settleOne(e) }
  action step = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleAny, same }
  }

  // 安全性
  val neverUsedTwice = used.size() <= issued
  // 保存。左は入口の側が、右は権利の側と届く途中が持つ。
  val everyEntryCounted =
    GATES.fold(0, (sum, g) => sum + admitted.get(g)) == used.size() + onTheWay.size() + awaiting.size() + cancelled.size()

  // 収束。前提は三つである。
  //   前提1 いつか閉場する。
  //   前提2 届く途中の記録は、いつか届く。翌日の正午までに端末を運ぶことが支える。
  //   前提3 取り消しを待つ一件は、いつか片付く。三日後の17時に主催者が引き受けることが支える。
  val settled = onTheWay == Set() and awaiting == Set()
  temporal gatesClose = weakFair(closeGates, open)
  temporal recordsArrive = weakFair(receiveAny, (onTheWay, used, awaiting))
  temporal excessIsSettled = weakFair(settleAny, (awaiting, cancelled))
  temporal settles = (gatesClose and recordsArrive and excessIsSettled) implies eventually(always(settled))
  temporal settlesWithoutCarrying = (gatesClose and excessIsSettled) implies eventually(always(settled))
  temporal settlesWithoutDeadline = (gatesClose and recordsArrive) implies eventually(always(settled))

  // 前件に届く例
  // 長瀬：1回の権利で、二つの入口から入る。後に届いた一件が取り消しを待つ。
  run oneRightTwoGatesTest =
    initWith(1).then(admit("down")).then(admit("up")).then(receive(("down", 1))).then(receive(("up", 1)))
      .expect(used == Set(("down", 1)) and awaiting == Set(("up", 1)))
  // 記録が、入った順と逆に届く。使い終えた回数は同じである。
  run arrivesInReverseTest =
    initWith(1).then(admit("down")).then(admit("up")).then(receive(("up", 1))).then(receive(("down", 1))).then(settleOne(("down", 1)))
      .expect(used == Set(("up", 1)) and cancelled == Set(("down", 1)) and settled)
  // 木内：残りのある権利なら、二つの入口から入っても、どちらも使い終えたになる。
  run enoughUsesLeftTest =
    initWith(2).then(admit("down")).then(admit("up")).then(receive(("down", 1))).then(receive(("up", 1)))
      .expect(used.size() == 2 and settled)
  // 同じ記録が、もう一度届く。
  run arrivesAgainTest =
    initWith(1).then(admit("down")).then(receive(("down", 1))).then(receiveAgain(("down", 1)))
      .expect(used.size() == 1 and awaiting == Set())
}
