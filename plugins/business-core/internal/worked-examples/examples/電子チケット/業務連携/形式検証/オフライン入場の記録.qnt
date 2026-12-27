// 本部のシステムと通信できない二つの入口が、同じ一つの権利で人を入れ、後で記録を合わせる（直した後）。
// 確かめる決まり：オフライン入場の記録の業務連携の「業務領域間で満たす不変条件」。
//
// 捨てたもの：来場者、認証手段、時刻、退場、ほかの権利。権利は一つで、発行した回数は1回か2回である。
// どの記録を使い終えたとするかは、回数に響かないので、どれでも選べることにした。選び方は「記録と数え方.qnt」で調べる。
// 入口は互いの変数を読まない。どちらも、朝に受け取った名簿の残りと、自分が入れた回数だけで決める。
//
// **二つの入口が同じ1回を使うことは、直した後も起きる。** 入ったことを、使い終えたことと分けた。
// 使い終えたかは、その日を締める時に、精算の側だけが決める。
//
//   安全性 usedWithinIssued  使い終えた回数が、発行した回数を超えない
//   保存   everyEntryCounted 入れた回数 ＝ 使い終えた ＋ まだ決めていない（届いていない、締めていない） ＋ 調べている ＋ 持ち主が負う ＋ 主催者が負う
//   疑い   excessOnlyWhenOver 調べている入場があるのは、発行した回数をすべて使い終えた後だけである
//   収束   settles           まだ決めていない回数と、調べている回数が、いつか0になり、そのまま変わらない
//
//   quint verify "オフライン入場の記録.qnt" --backend=tlc --invariants usedWithinIssued everyEntryCounted excessOnlyWhenOver → 違反なし
//   quint verify "オフライン入場の記録.qnt" --backend=tlc --temporal settles                              → 違反なし
//   quint verify "オフライン入場の記録.qnt" --backend=tlc --temporal settlesWithoutCarrying               → 違反。端末を運ばなければ、記録が届かないまま残る
//   quint verify "オフライン入場の記録.qnt" --backend=tlc --temporal settlesWithoutDeadline               → 違反。引き受ける人がいなければ、調べている一件が残る
//   quint verify "オフライン入場の記録.qnt" --backend=tlc --temporal settlesWithoutClosing                → 違反。閉場しなければ、届いた記録を締められない
//   quint verify "オフライン入場の記録.qnt" --backend=tlc --temporal settlesWithoutSettling               → 違反。締めなければ、届いた記録がまだ決めていないまま残る
//   quint verify "オフライン入場の記録.qnt" --backend=tlc --temporal neverExcess                          → 違反。四つの前提がすべて成り立ち、調べている入場も生まれる例がある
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
  var holder: Set[Entry]     // 持ち主が負うと決めた
  var organizer: Set[Entry]   // 主催者が負うと決めた

  action init = {
    nondet n = Set(1, 2).oneOf()
    initWith(n)
  }
  action initWith(n: int): bool = all {
    issued' = n, open' = true, admitted' = GATES.mapBy(_ => 0), closed' = false,
    onTheWay' = Set(), arrived' = Set(), used' = Set(), checking' = Set(), holder' = Set(), organizer' = Set(),
  }
  action keepGates = all { issued' = issued, open' = open, admitted' = admitted }

  // 入口の側。名簿の残りと、この入口が入れた回数だけを見る。
  action admit(g: str): bool = all {
    open, admitted.get(g) < issued,
    admitted' = admitted.setBy(g, n => n + 1),
    onTheWay' = onTheWay.union(Set((g, admitted.get(g) + 1))),
    issued' = issued, open' = open, arrived' = arrived, closed' = closed, used' = used, checking' = checking, holder' = holder, organizer' = organizer,
  }
  action closeGates = all {
    open, open' = false, issued' = issued, admitted' = admitted,
    onTheWay' = onTheWay, arrived' = arrived, closed' = closed, used' = used, checking' = checking, holder' = holder, organizer' = organizer,
  }

  // 精算の側。締めるまでは、届いた記録を置くだけである。期限に締めた後に届けば、残りがあれば使い終え、無ければ主催者が負う。
  action receive(e: Entry): bool = all {
    onTheWay.contains(e), onTheWay' = onTheWay.exclude(Set(e)), keepGates, closed' = closed, checking' = checking, holder' = holder,
    arrived' = if (closed) arrived else arrived.union(Set(e)),
    used' = if (closed and used.size() < issued) used.union(Set(e)) else used,
    organizer' = if (closed and used.size() >= issued) organizer.union(Set(e)) else organizer,
  }
  // 同じ入口の同じ番号が、もう一度届く。何も変えない。
  action receiveAgain(e: Entry): bool = all {
    arrived.union(used).union(checking).union(holder).union(organizer).contains(e), same,
  }
  // 閉場の後に締める。記録がそろったかは見ないので、期限に締める場合も含む。そろうまで待つ決まりは、ここでは調べない。
  // 発行した回数までを使い終えたとし、残りを調べる。
  action settleDay = {
    nondet chosen = arrived.powerset().filter(s => s.size() == (if (arrived.size() < issued) arrived.size() else issued)).oneOf()
    all {
      not(open), not(closed), closed' = true, keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, checking' = arrived.exclude(chosen), holder' = holder, organizer' = organizer,
    }
  }
  action putAway(e: Entry): bool = all {
    checking.contains(e), checking' = checking.exclude(Set(e)), holder' = holder, organizer' = organizer.union(Set(e)),
    keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, used' = used,
  }
  // 持ち主が一回分を負う。発行した回数にも、使い終えた回数にも加えない。
  action chargeHolder(e: Entry): bool = all {
    checking.contains(e), checking' = checking.exclude(Set(e)), holder' = holder.union(Set(e)), organizer' = organizer,
    keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, used' = used,
  }
  action same = all {
    keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, used' = used, checking' = checking, holder' = holder, organizer' = organizer,
  }

  action receiveAny = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receive(e) }
  action chargeHolderAny = all { checking != Set(), nondet e = checking.oneOf() chargeHolder(e) }
  action putAwayAny = all { checking != Set(), nondet e = checking.oneOf() putAway(e) }
  action step = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleDay, putAwayAny, chargeHolderAny, same }
  }

  // 安全性
  val usedWithinIssued = used.size() <= issued
  // 保存。左は入口の側が、右は精算の側と届く途中が持つ。
  val everyEntryCounted =
    GATES.fold(0, (sum, g) => sum + admitted.get(g)) == used.size() + (onTheWay.size() + arrived.size()) + checking.size() + holder.size() + organizer.size()

  // 疑い。残りのある権利の入場を、超えたとはしない。
  val excessOnlyWhenOver = checking != Set() implies used.size() == issued

  // 収束。前提は四つである。
  //   前提1 いつか閉場する。
  //   前提2 届く途中の記録は、いつか届く。翌日の正午までに端末を運ぶことが支える。
  //   前提3 閉場した日は、いつか締める。記録がそろうか、三日後の17時になることが支える。
  //   前提4 調べている一件は、いつか片付く。三日後の17時に主催者が引き受けることが支える。
  val settled = onTheWay == Set() and arrived == Set() and checking == Set()
  temporal gatesClose = weakFair(closeGates, open)
  temporal recordsArrive = weakFair(receiveAny, (onTheWay, arrived, used, organizer))
  temporal daysAreSettled = weakFair(settleDay, closed)
  temporal excessIsPutAway = weakFair(putAwayAny, (checking, organizer))
  temporal settles = (gatesClose and recordsArrive and daysAreSettled and excessIsPutAway) implies eventually(always(settled))
  temporal settlesWithoutCarrying = (gatesClose and daysAreSettled and excessIsPutAway) implies eventually(always(settled))
  temporal settlesWithoutDeadline = (gatesClose and recordsArrive and daysAreSettled) implies eventually(always(settled))

  temporal settlesWithoutClosing = (recordsArrive and daysAreSettled and excessIsPutAway) implies eventually(always(settled))
  temporal settlesWithoutSettling = (gatesClose and recordsArrive and excessIsPutAway) implies eventually(always(settled))
  // settles が空でないことを確かめる。前提がすべて成り立つと、調べている入場は生まれない、という誤った主張である。
  temporal neverExcess = (gatesClose and recordsArrive and daysAreSettled and excessIsPutAway) implies always(checking == Set())

  // 前件に届く例
  // 長瀬：1回の権利で、二つの入口から入る。一件は使い終え、一件は調べる。
  run oneRightTwoGatesTest =
    initWith(1).then(admit("down")).then(admit("up")).then(closeGates).then(receive(("up", 1))).then(receive(("down", 1))).then(settleDay)
      .expect(used.size() == 1 and checking.size() == 1).then(putAwayAny).expect(settled and organizer.size() == 1)
  // 残りのある権利なら、二つの入口から入っても、どちらも使い終えたになる。
  run enoughUsesLeftTest =
    initWith(2).then(admit("down")).then(admit("up")).then(closeGates).then(receive(("down", 1))).then(receive(("up", 1))).then(settleDay)
      .expect(used.size() == 2 and settled)
  // BDD-OFFLINE-ADMISSION-006：長瀬が一回分を負う。元の権利の使い終えた回数は、1回のままである。
  run holderBearsTest =
    initWith(1).then(admit("down")).then(admit("up")).then(closeGates).then(receive(("up", 1))).then(receive(("down", 1))).then(settleDay)
      .then(chargeHolderAny).expect(settled and used.size() == 1 and holder.size() == 1 and organizer == Set())
  // 期限に締めた後で、見つかった端末の記録が届く。
  run foundLateTest =
    initWith(1).then(admit("down")).then(admit("up")).then(closeGates).then(receive(("down", 1))).then(settleDay).then(receive(("up", 1)))
      .expect(used == Set(("down", 1)) and organizer == Set(("up", 1)))
  // 同じ記録が、もう一度届く。
  run arrivesAgainTest =
    initWith(1).then(admit("down")).then(receive(("down", 1))).then(receiveAgain(("down", 1))).expect(arrived.size() == 1)
  // 使い終えたと決めた記録が、締めた後にもう一度届いても、主催者が負うと決めた入場は増えない。
  run arrivesAgainAfterSettlingTest =
    initWith(1).then(admit("down")).then(closeGates).then(receive(("down", 1))).then(settleDay).then(receiveAgain(("down", 1)))
      .expect(used == Set(("down", 1)) and organizer == Set())
}
