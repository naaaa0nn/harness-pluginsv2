// 返金が何度届き、間に分け方を決め直し、割合を直しても、返ってきたお金を経費に残さないか（直した後）。
// 確かめる決まりと性質：
//   支払いの分け方の業務知識「返金の事業分」 → refundedItemLeavesNothing
//   支払いの分け方の業務知識「分け方を決める」（返金の当て先も一緒に決める）、状態不変条件3 → refundHitsItsItem、refundWithinLine
//   支払いの分け方の業務知識「経費に数える事業分」（当て先を待つ返金を引く） → waitingIsNotMore
//
// 一件の支払いは、品目1と品目2の5円ずつ、合わせて10円である。内訳は二行で、品目を入れ替えて決め直せる。
// 内訳の種類は、事業分（business）、私用分（private）、家事按分（rate）。割合は45%か40%で、途中で直せる。
// 返金は二回まで届く。一回で1円以上、一つの品目の返金の合計は5円までである。何の返金かは、槙野が正しく答える。
//
// 捨てたもの：取引先の負担と預けたお金（事業分が0円なので、私用分と同じに働く）、日付、内訳が一行だけの支払い、
// 一回の返金を二つの内訳に分けて当てること、読んでから確定するまでの重なり（「支払いの知らせと決定の重なり.qnt」で調べる）。
//
//   refundedItemLeavesNothing  全額が返り、当て先が決まった品目の事業分は0円になる
//   refundHitsItsItem          返金は、返された品目の内訳に当たる
//   refundWithinLine           内訳に当てた返金は、その内訳の金額を超えない
//   waitingIsNotMore           当て先を待つ間の事業分は、当て先が正しく決まった後の事業分より多くならない
//
//   quint verify "返金と決め直しの重なり.qnt" --backend=tlc --invariants refundedItemLeavesNothing refundHitsItsItem refundWithinLine waitingIsNotMore → 違反なし
//   quint test "返金と決め直しの重なり.qnt" → 前件に届く例
module refund_and_redecision {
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

  // 前件に届く例
  // 45%の品目の5円が、3円と2円に分かれて返る。事業分は2円から0円になる。BDD-BUSINESS-SHARE-007。
  run refundedInTwoPartsTest =
    init.then(decide(false, "rate", "private", Set())).expect(counted == 2)
      .then(refundArrives(1, 3, 1)).then(refundArrives(2, 2, 1)).then(decide(false, "rate", "private", Set(1, 2)))
      .expect(lineBusiness(1) == 0 and counted == 0 and allTargeted)
  // 私用の品目の返金が、当て先を待つ間は事業分から引かれ、当て先が決まると事業分が戻る。BDD-BUSINESS-SHARE-006。
  run waitingThenPrivateTest =
    init.then(decide(false, "business", "private", Set())).then(refundArrives(1, 5, 2)).expect(counted == 0 and settled == 5)
      .then(decide(false, "business", "private", Set(1))).expect(counted == 5)
  // 返金を当てた後に、行を入れ替えて決め直す。
  run redecidedAfterRefundTest =
    init.then(decide(false, "business", "private", Set())).then(refundArrives(1, 5, 2)).then(decide(false, "business", "private", Set(1)))
      .then(decide(true, "business", "private", Set(1))).expect(target.get(1) == 1 and decision.goods.get(1) == 2 and counted == 5)
  // 返金の後に、割合を45%から40%に直す。
  run rateCorrectedAfterRefundTest =
    init.then(decide(false, "rate", "private", Set())).then(refundArrives(1, 2, 1)).then(decide(false, "rate", "private", Set(1)))
      .then(correctRate).expect(lineBusiness(1) == 1 and rate == 40)
}
