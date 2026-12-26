// 本部のシステムと通信できない二つの入口が、同じ一つの権利で人を入れ、後で記録を合わせる（直した後）。
// 確かめる決まり：オフライン入場の記録の業務連携の「またいで満たす不変条件」。
//
// 捨てたもの：来場者、入れ方、時刻、退場、ほかの権利。権利は一つで、発行した回数は1回か2回である。
// どの記録を使い終えたとするかは、回数に響かないので、どれでも選べることにした。選び方は「記録と数え方.qnt」で調べる。
// 入口は互いの変数を読まない。どちらも、朝に受け取った名簿の残りと、自分が入れた回数だけで決める。
//
// **二つの入口が同じ1回を使うことは、直した後も起きる。** 入ったことを、使い終えたことと分けた。
// 使い終えたかは、その日を締める時に、精算の側だけが決める。
//
//   安全性 usedWithinIssued  使い終えた回数が、発行した回数を超えない
//   保存   everyEntryCounted 入れた回数 ＝ 使い終えた ＋ まだ決めていない（届いていない、締めていない） ＋ 調べている ＋ 数えないと決めた
//   収束   settles           まだ決めていない回数と、調べている回数が、いつか0になり、そのまま変わらない
//
//   quint verify "オフライン入場の記録.qnt" --backend=tlc --invariants usedWithinIssued everyEntryCounted → 違反なし
//   quint verify "オフライン入場の記録.qnt" --backend=tlc --temporal settles                              → 違反なし
//   quint verify "オフライン入場の記録.qnt" --backend=tlc --temporal settlesWithoutCarrying               → 違反。端末を運ばなければ、記録が届かないまま残る
//   quint verify "オフライン入場の記録.qnt" --backend=tlc --temporal settlesWithoutDeadline               → 違反。引き受ける人がいなければ、調べている一件が残る
//   quint test "オフライン入場の記録.qnt"                                                                → 前件に届く例
module offline_admission {
  type Entry = (str, int)   // 入口の名前と、通し番号
  pure val GATES: Set[str] = Set("down", "up")
  pure val ENTRIES: Set[Entry] = tuples(GATES, Set(1, 2))

  var issued: int             // 発行した回数。朝の名簿の残りも、これと同じである
  // 入口の側
  var open: bool
  var admitted: str -> int    // 入口ごとに、入れた回数
  // 届く途中と、精算の側
  var onTheWay: Set[Entry]
  var arrived: Set[Entry]     // 届いたが、まだ締めていない
  var closed: bool
  var used: Set[Entry]
  var checking: Set[Entry]
  var notCounted: Set[Entry]

  action init = {
    nondet n = Set(1, 2).oneOf()
    initWith(n)
  }
  action initWith(n: int): bool = all {
    issued' = n, open' = true, admitted' = GATES.mapBy(_ => 0), closed' = false,
    onTheWay' = Set(), arrived' = Set(), used' = Set(), checking' = Set(), notCounted' = Set(),
  }
  action keepGates = all { issued' = issued, open' = open, admitted' = admitted }

  // 入口の側。名簿の残りと、この入口が入れた回数だけを見る。
  action admit(g: str): bool = all {
    open, admitted.get(g) < issued,
    admitted' = admitted.setBy(g, n => n + 1),
    onTheWay' = onTheWay.union(Set((g, admitted.get(g) + 1))),
    issued' = issued, open' = open, arrived' = arrived, closed' = closed, used' = used, checking' = checking, notCounted' = notCounted,
  }
  action closeGates = all {
    open, open' = false, issued' = issued, admitted' = admitted,
    onTheWay' = onTheWay, arrived' = arrived, closed' = closed, used' = used, checking' = checking, notCounted' = notCounted,
  }

  // 精算の側。締めるまでは、届いた記録を置くだけである。期限に締めた後に届けば、残りがあれば使い終え、無ければ数えない。
  action receive(e: Entry): bool = all {
    onTheWay.contains(e), onTheWay' = onTheWay.exclude(Set(e)), keepGates, closed' = closed, checking' = checking,
    arrived' = if (closed) arrived else arrived.union(Set(e)),
    used' = if (closed and used.size() < issued) used.union(Set(e)) else used,
    notCounted' = if (closed and used.size() >= issued) notCounted.union(Set(e)) else notCounted,
  }
  // 同じ入口の同じ番号が、もう一度届く。何も変えない。
  action receiveAgain(e: Entry): bool = all {
    arrived.union(used).union(checking).union(notCounted).contains(e), same,
  }
  // 閉場の後に締める。記録がそろったかは見ないので、期限に締める場合も含む。そろうまで待つ決まりは、ここでは調べない。
  // 発行した回数までを使い終えたとし、残りを調べる。
  action settleDay = {
    nondet chosen = arrived.powerset().filter(s => s.size() == (if (arrived.size() < issued) arrived.size() else issued)).oneOf()
    all {
      not(open), not(closed), closed' = true, keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, checking' = arrived.exclude(chosen), notCounted' = notCounted,
    }
  }
  action putAway(e: Entry): bool = all {
    checking.contains(e), checking' = checking.exclude(Set(e)), notCounted' = notCounted.union(Set(e)),
    keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, used' = used,
  }
  action same = all {
    keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, used' = used, checking' = checking, notCounted' = notCounted,
  }

  action receiveAny = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receive(e) }
  action putAwayAny = all { checking != Set(), nondet e = checking.oneOf() putAway(e) }
  action step = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleDay, putAwayAny, same }
  }

  // 安全性
  val usedWithinIssued = used.size() <= issued
  // 保存。左は入口の側が、右は精算の側と届く途中が持つ。
  val everyEntryCounted =
    GATES.fold(0, (sum, g) => sum + admitted.get(g)) == used.size() + (onTheWay.size() + arrived.size()) + checking.size() + notCounted.size()

  // 収束。前提は四つである。
  //   前提1 いつか閉場する。
  //   前提2 届く途中の記録は、いつか届く。翌日の正午までに端末を運ぶことが支える。
  //   前提3 閉場した日は、いつか締める。記録がそろうか、三日後の17時になることが支える。
  //   前提4 調べている一件は、いつか片付く。三日後の17時に主催者が引き受けることが支える。
  val settled = onTheWay == Set() and arrived == Set() and checking == Set()
  temporal gatesClose = weakFair(closeGates, open)
  temporal recordsArrive = weakFair(receiveAny, (onTheWay, arrived, used, notCounted))
  temporal daysAreSettled = weakFair(settleDay, closed)
  temporal excessIsPutAway = weakFair(putAwayAny, (checking, notCounted))
  temporal settles = (gatesClose and recordsArrive and daysAreSettled and excessIsPutAway) implies eventually(always(settled))
  temporal settlesWithoutCarrying = (gatesClose and daysAreSettled and excessIsPutAway) implies eventually(always(settled))
  temporal settlesWithoutDeadline = (gatesClose and recordsArrive and daysAreSettled) implies eventually(always(settled))

  // 前件に届く例
  // 長瀬：1回の権利で、二つの入口から入る。一件は使い終え、一件は調べる。
  run oneRightTwoGatesTest =
    initWith(1).then(admit("down")).then(admit("up")).then(closeGates).then(receive(("up", 1))).then(receive(("down", 1))).then(settleDay)
      .expect(used.size() == 1 and checking.size() == 1).then(putAwayAny).expect(settled and notCounted.size() == 1)
  // 残りのある権利なら、二つの入口から入っても、どちらも使い終えたになる。
  run enoughUsesLeftTest =
    initWith(2).then(admit("down")).then(admit("up")).then(closeGates).then(receive(("down", 1))).then(receive(("up", 1))).then(settleDay)
      .expect(used.size() == 2 and settled)
  // 期限に締めた後で、見つかった端末の記録が届く。
  run foundLateTest =
    initWith(1).then(admit("down")).then(admit("up")).then(closeGates).then(receive(("down", 1))).then(settleDay).then(receive(("up", 1)))
      .expect(used == Set(("down", 1)) and notCounted == Set(("up", 1)))
  // 同じ記録が、もう一度届く。
  run arrivesAgainTest =
    initWith(1).then(admit("down")).then(receive(("down", 1))).then(receiveAgain(("down", 1))).expect(arrived.size() == 1)
}
