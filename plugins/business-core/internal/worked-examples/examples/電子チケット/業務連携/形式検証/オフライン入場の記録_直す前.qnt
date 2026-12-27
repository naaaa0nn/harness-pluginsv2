// オフライン入場の記録.qnt の決まりを、一つずつ変える。w が、変えた決まりの名前である。asAgreed は、今の決まりと同じに動く。
// 状態と性質の意味は、オフライン入場の記録.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module offline_admission_before {
  type Entry = (str, int)   // 入口の名前と、通し番号
  pure val GATES: Set[str] = Set("down", "up", "third")   // 川下口、川上口と、催しが増やした三つめ
  pure val ENTRIES: Set[Entry] = tuples(GATES, Set(1, 2))

  var issued: int             // 発行した回数。オフライン入場の権利は一日だけに使えるので、朝の名簿の残りも、これと同じである
  // 入口の側
  var open: bool
  var admitted: str -> int    // 入口ごとに、入れた回数
  // 届く途中と、集計の側
  var onTheWay: Set[Entry]
  var arrived: Set[Entry]     // 届いたが、まだ締めていない
  var closed: bool
  var used: Set[Entry]        // 使い終えた
  var excess: Set[Entry]      // 超えた

  action init = {
    nondet n = Set(1, 2).oneOf()
    initWith(n)
  }
  action initWith(n: int): bool = all {
    issued' = n, open' = true, admitted' = GATES.mapBy(_ => 0), closed' = false,
    onTheWay' = Set(), arrived' = Set(), used' = Set(), excess' = Set(),
  }
  action keepGates = all { issued' = issued, open' = open, admitted' = admitted }
  action keepCount = all { arrived' = arrived, closed' = closed, used' = used, excess' = excess }

  // 入口の側。名簿の残りと、この入口が入れた回数だけを見る。
  action admit(g: str): bool = all {
    open, admitted.get(g) < issued,
    admitted' = admitted.setBy(g, n => n + 1),
    onTheWay' = onTheWay.union(Set((g, admitted.get(g) + 1))),
    issued' = issued, open' = open, keepCount,
  }
  action closeGates = all { open, open' = false, issued' = issued, admitted' = admitted, onTheWay' = onTheWay, keepCount }
  action same = all { keepGates, onTheWay' = onTheWay, keepCount }

  // 集計の側。again は、もう受け取った記録が、もう一度届いたことである。
  action receive(w: str, e: Entry, again: bool): bool = {
    val asUsed = w == "lateAsUsed" or (used.size() < issued and w != "lateIgnoresUsesLeft")
    all {
      onTheWay' = if (again) onTheWay else onTheWay.exclude(Set(e)), keepGates, closed' = closed,
      arrived' = if (closed) arrived else arrived.union(Set(e)),
      used' = if (closed and asUsed) used.union(Set(e)) else used,
      excess' = if (closed and not(asUsed) and w != "dropLate") excess.union(Set(e)) else excess,
    }
  }
  action receiveAny(w: str): bool = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receive(w, e, false) }
  action receiveAgain(w: str, e: Entry): bool = all {
    arrived.union(used).union(excess).contains(e), if (w == "againAsNew") receive(w, e, true) else same,
  }
  action settleDay(w: str): bool = {
    val most = if (w == "settleAll") arrived.size() else if (w == "secondIsExcess") 1 else issued
    nondet chosen = arrived.powerset().filter(s => s.size() == (if (arrived.size() < most) arrived.size() else most)).oneOf()
    all {
      not(open) or w == "settleWhileOpen", not(closed), closed' = true, keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, excess' = if (w == "dropExcess") Set() else arrived.exclude(chosen),
    }
  }
  action plan(w: str): bool = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny(w), receiveAgain(w, e), settleDay(w), same }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")                       // 決まりを変えない。どの性質も通る
  action stepSettleAll = plan("settleAll")                     // 締める時に、届いた記録を、すべて使い終えたとする
  action stepLateAsUsed = plan("lateAsUsed")                   // 締めた後に届いた記録を、残りを見ずに使い終えたとする
  action stepSettleWhileOpen = plan("settleWhileOpen")         // 閉場する前にも締める
  action stepDropExcess = plan("dropExcess")                   // 締める時に、超えた記録を捨てる
  action stepDropLate = plan("dropLate")                       // 締めた後に届いて、残りの無い記録を捨てる
  action stepAgainAsNew = plan("againAsNew")                   // もう一度届いた記録を、新しい記録として受ける
  action stepSecondIsExcess = plan("secondIsExcess")           // 締める時に、二件めからを、すべて超えたとする
  action stepLateIgnoresUsesLeft = plan("lateIgnoresUsesLeft") // 締めた後に届いた記録を、残りがあっても、超えたとする

  // 安全性
  val usedWithinIssued = used.size() <= issued
  // 保存。左は入口の側が、右は集計の側と届く途中が持つ。
  val everyEntryCounted = GATES.fold(0, (sum, g) => sum + admitted.get(g)) == used.size() + (onTheWay.size() + arrived.size()) + excess.size()
  // 残りのある権利の入場を、超えたとはしない。
  val excessOnlyWhenOver = excess != Set() implies used.size() >= issued
}
