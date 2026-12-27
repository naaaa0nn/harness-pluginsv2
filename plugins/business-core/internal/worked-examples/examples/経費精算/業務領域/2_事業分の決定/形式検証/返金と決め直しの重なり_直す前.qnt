// 返金が何度届き、間に分け方を決め直し、割合を直しても、返ってきたお金を経費に残さないか（条件を外したもの）。
// 確かめる決まり、性質、捨てたものは「返金と決め直しの重なり.qnt」と同じである。そこから、条件を一つずつ外した形を並べる。
//
//   quint verify "返金と決め直しの重なり_直す前.qnt" --backend=tlc --invariants refundedItemLeavesNothingIfByRate
//     → 違反。全額が二回に分かれて返ると、端数の1円が経費に残る。
//   同じく --invariants waitingIsNotMoreIfIgnored
//     → 違反。事業分の品目が返品されても、当て先が決まるまで、経費に全額が残る。
//   同じく --step=stepKeepTarget --invariants refundHitsItsItem
//     → 違反。行を入れ替えて決め直すと、返金が別の品目に当たる。
//   同じく --step=stepKeepTarget --invariants refundWithinLine
//     → 違反。一つの行に、その行の金額より多い返金が当たる。
module refund_and_redecision_before {
  pure val LINES: Set[int] = Set(1, 2)
  pure val ITEM_YEN: int = 5
  pure val KINDS: Set[str] = Set("business", "private", "rate")

  type Refund = { yen: int, goods: int }                       // yen が0なら、まだ届いていない
  type Decision = { goods: int -> int, kind: int -> str }       // 内訳の行ごとの、品目と種類
  var decision: Decision
  var target: int -> int                                       // 返金ごとの、当てた内訳の行。0は当て先を待つ
  var refunds: int -> Refund
  var rate: int

  pure def percent(kind: str, r: int): int = if (kind == "business") 100 else if (kind == "rate") r else 0
  pure def share(yen: int, kind: str, r: int): int = yen * percent(kind, r) / 100
  // ある行に、n 回目までに当てた返金の合計。
  def refundedUpTo(line: int, n: int): int =
    LINES.filter(i => i <= n and target.get(i) == line).fold(0, (a, i) => a + refunds.get(i).yen)
  // 返金の事業分：返す前の残りの事業分から、返した後の残りの事業分を引く。
  def refundShare(i: int): int = {
    val line = target.get(i)
    val kind = decision.kind.get(line)
    share(ITEM_YEN - refundedUpTo(line, i - 1), kind, rate) - share(ITEM_YEN - refundedUpTo(line, i), kind, rate)
  }
  def lineBusiness(line: int): int =
    share(ITEM_YEN, decision.kind.get(line), rate) - LINES.filter(i => target.get(i) == line).fold(0, (a, i) => a + refundShare(i))
  val waiting: int = LINES.filter(i => target.get(i) == 0).fold(0, (a, i) => a + refunds.get(i).yen)
  // 経費に数える事業分：当て先を待つ返金は、全額を事業分から引く。
  val counted: int = {
    val rest = lineBusiness(1) + lineBusiness(2) - waiting
    if (rest > 0) rest else 0
  }

  action init = all {
    decision' = { goods: LINES.mapBy(l => l), kind: LINES.mapBy(_ => "business") },
    target' = LINES.mapBy(_ => 0), refunds' = LINES.mapBy(_ => { yen: 0, goods: 1 }), rate' = 45,
  }
  def refundedOf(goods: int): int = LINES.filter(i => refunds.get(i).goods == goods).fold(0, (a, i) => a + refunds.get(i).yen)
  action refundArrives(i: int, yen: int, goods: int): bool = all {
    refunds.get(i).yen == 0, i == 2 implies refunds.get(1).yen > 0, refundedOf(goods) + yen <= ITEM_YEN,
    refunds' = refunds.set(i, { yen: yen, goods: goods }), decision' = decision, target' = target, rate' = rate,
  }
  // 決め直すときは、返金の当て先も一緒に決める。chosen に無い返金は、当て先を待つ。
  action decide(swap: bool, k1: str, k2: str, chosen: Set[int]): bool = {
    val goods = LINES.mapBy(l => if (swap) 3 - l else l)
    all {
      decision' = { goods: goods, kind: LINES.mapBy(l => if (goods.get(l) == 1) k1 else k2) },
      target' = LINES.mapBy(i => if (chosen.contains(i) and refunds.get(i).yen > 0) (if (goods.get(1) == refunds.get(i).goods) 1 else 2) else 0),
      refunds' = refunds, rate' = rate,
    }
  }
  action correctRate = all { rate' = 40, decision' = decision, target' = target, refunds' = refunds }
  action stutter = all { rate' = rate, decision' = decision, target' = target, refunds' = refunds }
  action step = {
    nondet i = LINES.oneOf()
    nondet yen = 1.to(ITEM_YEN).oneOf()
    nondet goods = LINES.oneOf()
    nondet swap = Set(true, false).oneOf()
    nondet k1 = KINDS.oneOf()
    nondet k2 = KINDS.oneOf()
    nondet chosen = Set(Set(), Set(1), Set(2), Set(1, 2)).oneOf()
    any { refundArrives(i, yen, goods), decide(swap, k1, k2, chosen), correctRate, stutter }
  }

  val allTargeted = LINES.forall(i => refunds.get(i).yen > 0 implies target.get(i) > 0)
  val refundedItemLeavesNothing = LINES.forall(l =>
    (allTargeted and refundedOf(decision.goods.get(l)) == ITEM_YEN) implies lineBusiness(l) == 0)
  val refundHitsItsItem = LINES.forall(i => target.get(i) > 0 implies decision.goods.get(target.get(i)) == refunds.get(i).goods)
  val refundWithinLine = LINES.forall(l => refundedUpTo(l, 2) <= ITEM_YEN)
  // 当て先がすべて正しく決まったときの事業分。
  val settled: int = LINES.fold(0, (a, l) => a + share(ITEM_YEN - refundedOf(decision.goods.get(l)), decision.kind.get(l), rate))
  val waitingIsNotMore = counted <= settled

  // 案1：返金のたびに、返金額に割合を掛けて切り捨てた額を引く。
  def lineBusinessByRate(line: int): int = share(ITEM_YEN, decision.kind.get(line), rate)
    - LINES.filter(i => target.get(i) == line).fold(0, (a, i) => a + share(refunds.get(i).yen, decision.kind.get(line), rate))
  val refundedItemLeavesNothingIfByRate = LINES.forall(l =>
    (allTargeted and refundedOf(decision.goods.get(l)) == ITEM_YEN) implies lineBusinessByRate(l) == 0)

  // 案2：当て先を待つ返金を、事業分から引かない。
  val waitingIsNotMoreIfIgnored = lineBusiness(1) + lineBusiness(2) <= settled

  // 案3：決め直しても、返金の当て先を前の行の番号のまま残す。
  action decideKeepingTarget(swap: bool, k1: str, k2: str, chosen: Set[int]): bool = {
    val goods = LINES.mapBy(l => if (swap) 3 - l else l)
    all {
      decision' = { goods: goods, kind: LINES.mapBy(l => if (goods.get(l) == 1) k1 else k2) },
      target' = LINES.mapBy(i => if (target.get(i) > 0) target.get(i)
        else if (chosen.contains(i) and refunds.get(i).yen > 0) (if (goods.get(1) == refunds.get(i).goods) 1 else 2) else 0),
      refunds' = refunds, rate' = rate,
    }
  }
  action stepKeepTarget = {
    nondet i = LINES.oneOf()
    nondet yen = 1.to(ITEM_YEN).oneOf()
    nondet goods = LINES.oneOf()
    nondet swap = Set(true, false).oneOf()
    nondet k1 = KINDS.oneOf()
    nondet k2 = KINDS.oneOf()
    nondet chosen = Set(Set(), Set(1), Set(2), Set(1, 2)).oneOf()
    any { refundArrives(i, yen, goods), decideKeepingTarget(swap, k1, k2, chosen), correctRate, stutter }
  }
}
