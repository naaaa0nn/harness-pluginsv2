// 一人が、買うことと、譲られることと、リセールで買うことで得た、同じ種類の券の枚数を、二つの業務が合わせて上限の5枚に保てるか。
// 決まり：一人が持てる枚数の業務連携の「業務領域間で満たす不変条件」と「枚数を増やす操作は、同じ人の同じ種類について、一つずつ確定する」。
//   withinLimit          持っている枚数が、上限を超えない
//   countedOnce          数えた枚数が、買った枚数と得た枚数から手放した枚数を引いたものと同じである
//   refusedOnlyWhenFull  上限を超えないのに断らない
module holding_limit {
  pure val OPS: Set[int] = Set(1, 2, 3)
  pure val LIMIT: int = 5

  // state は、none、read（持っている枚数を読み終え、確定を待つ）、done（成立した）、refused（断られた）。
  type Op = { state: str, way: str, quantity: int }
  var ops: int -> Op
  var tickets: int      // 譲渡と発券の記録で、いま持っている券の枚数
  var truth: int        // 買った枚数と得た枚数から、手放した枚数を引いた、本当の枚数（検査のためだけに持つ）
  var given: int        // 手放した枚数（調べる範囲を閉じるためだけに持つ）
  var needless: bool    // 上限を超えないのに断った（検査のためだけに持つ）

  action init = {
    all { ops' = OPS.mapBy(_ => { state: "none", way: "buy", quantity: 0 }), tickets' = 0, truth' = 0, given' = 0, needless' = false }
  }
  action read(i: int, way: str, n: int): bool = all {
    ops.get(i).state == "none", OPS.forall(j => j < i implies ops.get(j).state != "none"), way == "buy" or n == 1, tickets + n <= LIMIT,
    ops' = ops.set(i, { state: "read", way: way, quantity: n }), tickets' = tickets, truth' = truth, given' = given, needless' = needless,
  }
  // 同じ人の同じ種類を増やす操作は、二つの業務領域を通して一つずつ確定し、その時の枚数を数え直す。買った券は、購入の成立と同時に、その人の券になる。
  action commit(i: int): bool = {
    val o = ops.get(i)
    val ok = tickets + o.quantity <= LIMIT
    all {
      o.state == "read", ops' = ops.set(i, { ...o, state: if (ok) "done" else "refused" }),
      tickets' = if (ok) tickets + o.quantity else tickets, truth' = if (ok) truth + o.quantity else truth,
      given' = given, needless' = (needless or (not(ok) and truth + o.quantity <= LIMIT)),
    }
  }
  // 譲るか、リセールで売れて、一枚減る。待たせない。
  action giveAway = all {
    tickets > 0, given < 2, tickets' = tickets - 1, truth' = truth - 1, given' = given + 1, ops' = ops, needless' = needless,
  }
  action stutter = all { ops' = ops, tickets' = tickets, truth' = truth, given' = given, needless' = needless }
  action step = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = 1.to(LIMIT).oneOf()
    any { read(i, way, n), commit(i), giveAway, stutter }
  }

  val withinLimit = truth <= LIMIT
  val countedOnce = tickets == truth
  val refusedOnlyWhenFull = not(needless)

  // 前件に届く例
  // 購入とリセールでの購入が重なるが、上限に収まるので、どちらも成立する。
  run bothFitTest =
    init.then(read(1, "buy", 3)).then(read(2, "resale", 1)).then(commit(2)).then(commit(1)).expect(tickets == 4)
  // BDD-TICKET-HOLDING-LIMIT-005：買った2枚に、譲られた1枚を足す。
  run boughtThenReceivedTest =
    init.then(read(1, "buy", 2)).then(commit(1)).then(read(2, "receive", 1)).then(commit(2)).expect(tickets == 3)
  // BDD-TICKET-HOLDING-LIMIT-001：4枚持つ人の購入と受け取りが、どちらも4枚と読む。受け取りが先に確定する。
  run receivedFirstTest =
    init.then(read(1, "buy", 4)).then(commit(1)).then(read(2, "buy", 1)).then(read(3, "receive", 1)).then(commit(3)).then(commit(2)).expect(tickets == 5 and ops.get(2).state == "refused")
  // 同じ場面で、購入が先に確定する。
  run boughtFirstTest =
    init.then(read(1, "buy", 4)).then(commit(1)).then(read(2, "buy", 1)).then(read(3, "receive", 1)).then(commit(2)).then(commit(3)).expect(tickets == 5 and ops.get(3).state == "refused")
  // 二枚の受け取りが重なる。
  run twoReceivesTest =
    init.then(read(1, "buy", 4)).then(commit(1)).then(read(2, "receive", 1)).then(read(3, "receive", 1)).then(commit(2)).then(commit(3)).expect(tickets == 5 and ops.get(3).state == "refused")
  // 1枚を譲った後に、また1枚買う。
  run boughtAgainTest =
    init.then(read(1, "buy", 5)).then(commit(1)).then(giveAway).then(read(2, "buy", 1)).then(commit(2)).expect(tickets == 5)
}
