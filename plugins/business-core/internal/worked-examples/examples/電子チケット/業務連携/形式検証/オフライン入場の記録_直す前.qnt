// オフライン入場の記録.qnt の決まりを、一つずつ変える。w が、変えた決まりの名前である。asAgreed は、今の決まりと同じに動く。
// 状態と性質の意味は、オフライン入場の記録.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module offline_admission_before {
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

  val received = arrived.union(used).union(excess).union(other)
  def toldOther(s: Set[Entry]): Set[Entry] = s.filter(f => swaps.exists(w => w.about == f and s.contains(w.by)))
  // 数え方。late は、締めた後に届いた記録で、締める時は空である。
  action countAll(w: str, s: Set[Entry], late: Set[Entry]): bool = {
    val o = if (w == "otherCounted") Set() else toldOther(s)
    val kept = used.exclude(o)
    val waiting = s.exclude(o).exclude(kept)
    val room =
      if (w == "settleAll" and late == Set()) waiting.size()
      else if (w == "secondIsExcess" and late == Set()) 1
      else if (w == "lateAsUsed" and late != Set()) waiting.size()
      else if (w == "lateIgnoresUsesLeft" and late != Set()) 0
      else issued - kept.size()
    nondet more = waiting.powerset().filter(m => m.size() == (if (waiting.size() < room) waiting.size() else room)).oneOf()
    val left = waiting.exclude(more)
    all { arrived' = Set(), used' = kept.union(more), other' = o,
      excess' = if (w == "dropExcess" and late == Set()) Set() else if (w == "dropLate") left.exclude(late) else left }
  }
  // 集計の側。again は、もう受け取った記録が、もう一度届いたことである。
  action receive(w: str, e: Entry, again: bool): bool = all {
    onTheWay' = if (again) onTheWay else onTheWay.exclude(Set(e)), keepGates, closed' = closed,
    if (again) all { arrived' = arrived, used' = used, other' = other, excess' = if (closed) excess.union(Set(e)) else excess }
    else if (closed) countAll(w, received.union(Set(e)), Set(e))
    else all { arrived' = arrived.union(Set(e)), used' = used, excess' = excess, other' = other },
  }
  action receiveAny(w: str): bool = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receive(w, e, false) }
  action receiveAgain(w: str, e: Entry): bool = all {
    received.contains(e), if (w == "againAsNew") receive(w, e, true) else same,
  }
  action settleDay(w: str): bool = all {
    not(open) or w == "settleWhileOpen", not(closed), closed' = true, keepGates, onTheWay' = onTheWay, countAll(w, received, Set()),
  }
  action plan(w: str): bool = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    nondet k = Set(1, 2).oneOf()
    any { admit(g), admitAfterOther(g, k), closeGates, receiveAny(w), receiveAgain(w, e), settleDay(w), same }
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
  action stepOtherCounted = plan("otherCounted")               // 別の人だったと決めた入場も、ほかの入場と同じに数える
  action stepLateIgnoresUsesLeft = plan("lateIgnoresUsesLeft") // 締めた後に届いた記録を、残りがあっても、超えたとする

  // 安全性
  val usedWithinIssued = used.size() <= issued
  // 保存。左は入口の側が、右は集計の側と届く途中が持つ。
  val everyEntryCounted = GATES.fold(0, (sum, g) => sum + admitted.get(g)) == used.size() + (onTheWay.size() + arrived.size()) + excess.size() + other.size()
  // 残りのある権利の入場を、超えたとはしない。
  val excessOnlyWhenOver = excess != Set() implies used.size() >= issued
  // 別の人だったと決めた入場を、使い終えたとはしない。
  val otherNeverUsed = closed implies used.intersect(toldOther(received)) == Set()
}
