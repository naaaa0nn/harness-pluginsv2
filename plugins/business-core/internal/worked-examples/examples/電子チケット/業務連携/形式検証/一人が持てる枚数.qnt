// 購入と、譲渡の受け取りと、リセールでの購入が重なっても、一人が上限より多く持たないか（直した後）。
// 確かめる決まりと性質：
//   一人が持てる枚数の業務連携「許さない状態の組み合わせ」の一つめ、
//   BDD-TICKET-HOLDING-LIMIT-001、002、BDD-TICKET-ISSUING-023                → withinLimit
//   同じ節の二つめと三つめ、「件数の内訳と、片付く期限」の二つの式、BDD-TICKET-HOLDING-LIMIT-003 → countedOnce
//   「枚数を減らす操作と、取り上げた券を戻すことは、待たせない」、BDD-TICKET-HOLDING-LIMIT-004          → refusedOnlyWhenFull
//   「件数の内訳と、片付く期限」の、まだ券を渡していない枚数が0枚になること       → allHandedOver
//
// 一人の、一つの種類の枚数だけを写す。上限は5枚を2枚に縮めた。
// 枚数を増やす操作は三件で、それぞれ、購入（buy）、譲渡の受け取り（receive）、リセールでの購入（resale）のどれかである。
// どれも「持っている枚数を読む」と「確定する」の二歩に分け、間にほかの操作が何度でも確定する。
// 購入は、売れた後で、譲渡と発券が券を渡すまで、間がある。券を渡すことは一歩で、購入の枚数から券の枚数へ移す。
//
// 捨てたもの：エリアの定員、期限、券の種類の中身、ほかの人。譲る相手が断られた時に元の持ち主へ残ることは「券の操作の重なり.qnt」で調べる。
//
//   withinLimit         本当に持っている枚数が、取り上げが誤りで戻した券を除いて、上限以下である
//   countedOnce         数えた枚数（渡した券と、まだ渡していない購入）が、買った、得た、手放した、戻された枚数から求めた、本当の枚数と同じである
//   refusedOnlyWhenFull 断ったのは、確定の時点で、上限を超える求めだけである
//   allHandedOver       売れた購入の券は、いつかすべて渡される
//
//   quint verify "一人が持てる枚数.qnt" --backend=tlc --invariants withinLimit countedOnce refusedOnlyWhenFull → 違反なし
//   quint verify "一人が持てる枚数.qnt" --backend=tlc --temporal allHandedOver                         → 違反なし
//   quint verify "一人が持てる枚数.qnt" --backend=tlc --temporal allHandedOverWithoutFollowUp         → 違反。券を渡す人がいなければ、渡していない購入が残る
//   quint test "一人が持てる枚数.qnt"                                                              → 前件に届く例
module holding_limit {
  pure val OPS: Set[int] = Set(1, 2, 3)
  pure val LIMIT: int = 2

  // state は、none、read（持っている枚数を読み終え、確定を待つ）、done（成立した）、refused（断られた）。
  type Op = { state: str, way: str, quantity: int }
  var ops: int -> Op
  var tickets: int          // 譲渡と発券の記録で、いま持っている券の枚数
  var pending: int -> int   // 売れたが、まだ券を渡していない購入の枚数。購入ごと
  var truth: int            // 買った枚数と得た枚数から、手放した枚数を引いた、本当の枚数（検査のためだけに持つ）
  var given: int            // 手放した枚数（調べる範囲を閉じるためだけに持つ）
  var taken: int            // 取り上げられていて、戻せる枚数
  var returned: int         // 取り上げが誤りで、戻した枚数
  var needless: bool        // 上限を超えないのに断った（検査のためだけに持つ）

  def held: int = tickets + OPS.fold(0, (sum, i) => sum + pending.get(i))

  action init = all {
    ops' = OPS.mapBy(_ => { state: "none", way: "buy", quantity: 0 }), tickets' = 0, pending' = OPS.mapBy(_ => 0),
    truth' = 0, given' = 0, taken' = 0, returned' = 0, needless' = false,
  }
  action read(i: int, way: str, n: int): bool = all {
    ops.get(i).state == "none", OPS.forall(j => j < i implies ops.get(j).state != "none"),
    way == "buy" or n == 1, held + n <= LIMIT,
    ops' = ops.set(i, { state: "read", way: way, quantity: n }),
    tickets' = tickets, pending' = pending, truth' = truth, given' = given, taken' = taken, returned' = returned, needless' = needless,
  }
  action accept(i: int): bool = {
    val o = ops.get(i)
    all {
      ops' = ops.set(i, { ...o, state: "done" }), truth' = truth + o.quantity, given' = given, taken' = taken, returned' = returned, needless' = needless,
      tickets' = if (o.way == "buy") tickets else tickets + o.quantity,
      pending' = if (o.way == "buy") pending.set(i, o.quantity) else pending,
    }
  }
  action refuse(i: int): bool = all {
    ops' = ops.setBy(i, o => { ...o, state: "refused" }), needless' = (needless or truth + ops.get(i).quantity <= LIMIT),
    tickets' = tickets, pending' = pending, truth' = truth, given' = given, taken' = taken, returned' = returned,
  }
  // 同じ人の同じ種類を増やす操作は、二つの業務領域を通して一つずつ確定し、その時の枚数を数え直す。
  action commit(i: int): bool = all {
    ops.get(i).state == "read", if (held + ops.get(i).quantity <= LIMIT) accept(i) else refuse(i),
  }
  // 券を渡す。購入の枚数から、券の枚数へ、一度に移す。
  action handOver(i: int): bool = all {
    pending.get(i) > 0, tickets' = tickets + pending.get(i), pending' = pending.set(i, 0),
    ops' = ops, truth' = truth, given' = given, taken' = taken, returned' = returned, needless' = needless,
  }
  action handOverAny = { nondet i = OPS.oneOf() handOver(i) }
  // 譲るか、リセールで売れて、一枚減る。待たせない。
  action giveAway = all {
    tickets > 0, given < 2, tickets' = tickets - 1, truth' = truth - 1, given' = given + 1, taken' = taken, returned' = returned,
    ops' = ops, pending' = pending, needless' = needless,
  }
  // 不正な転売と決めて取り上げる。誤りと分かれば、上限を確かめずに戻す。どちらも待たせない。
  action withdraw = all {
    tickets > 0, given < 2, tickets' = tickets - 1, truth' = truth - 1, given' = given + 1, taken' = taken + 1, returned' = returned,
    ops' = ops, pending' = pending, needless' = needless,
  }
  action giveBack = all {
    taken > 0, tickets' = tickets + 1, truth' = truth + 1, given' = given, taken' = taken - 1, returned' = returned + 1,
    ops' = ops, pending' = pending, needless' = needless,
  }
  action stutter = all {
    ops' = ops, tickets' = tickets, pending' = pending, truth' = truth, given' = given, taken' = taken, returned' = returned, needless' = needless,
  }
  action step = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = Set(1, 2).oneOf()
    any { read(i, way, n), commit(i), handOver(i), giveAway, withdraw, giveBack, stutter }
  }

  val withinLimit = truth - returned <= LIMIT
  val countedOnce = held == truth
  val refusedOnlyWhenFull = not(needless)

  // 前提は、売れた購入が残っていれば、いつか誰かが券を渡すことである。翌日に古川が残りを確かめて渡すことが支える。
  temporal allHandedOver = weakFair(handOverAny, (tickets, pending)) implies always(eventually(OPS.forall(i => pending.get(i) == 0)))
  temporal allHandedOverWithoutFollowUp = always(eventually(OPS.forall(i => pending.get(i) == 0)))

  // 前件に届く例
  // BDD-TICKET-HOLDING-LIMIT-001：受け取りが先に確定すると、購入は売れない。
  run receivedFirstTest =
    init.then(read(1, "receive", 1)).then(commit(1)).then(read(2, "buy", 1)).then(read(3, "receive", 1)).then(commit(3)).then(commit(2))
      .expect(ops.get(3).state == "done" and ops.get(2).state == "refused" and truth == 2)
  // BDD-TICKET-HOLDING-LIMIT-002：購入が先に確定すると、受け取りが断られる。券をまだ渡していなくても、同じである。
  run boughtFirstTest =
    init.then(read(1, "receive", 1)).then(commit(1)).then(read(2, "buy", 1)).then(read(3, "receive", 1)).then(commit(2)).then(commit(3))
      .expect(ops.get(2).state == "done" and ops.get(3).state == "refused" and pending.get(2) == 1 and truth == 2)
  // BDD-TICKET-HOLDING-LIMIT-003：券を渡す前の購入で上限に達していれば、受け取れない。渡した後も、枚数は同じである。
  run notHandedOverTest =
    init.then(read(1, "buy", 2)).then(commit(1)).then(read(2, "receive", 1)).fail()
  run handedOverTest =
    init.then(read(1, "buy", 2)).then(commit(1)).expect(held == 2).then(handOver(1)).expect(held == 2 and tickets == 2)
  // BDD-TICKET-HOLDING-LIMIT-004：一枚を譲れば、また一枚買える。
  run boughtAgainTest =
    init.then(read(1, "buy", 2)).then(commit(1)).then(handOver(1)).then(giveAway).then(read(2, "buy", 1)).then(commit(2))
      .expect(ops.get(2).state == "done" and truth == 2)
  // BDD-TICKET-ISSUING-023：二枚の受け取りが重なる。
  run twoReceivesTest =
    init.then(read(1, "buy", 1)).then(commit(1)).then(read(2, "receive", 1)).then(read(3, "receive", 1)).then(commit(2)).then(commit(3))
      .expect(ops.get(2).state == "done" and ops.get(3).state == "refused")
  // BDD-TICKET-ISSUING-025：取り上げられた後にもう一枚買い、上限まで持つ人にも、券を戻す。その後は買えない。
  run givenBackOverLimitTest =
    init.then(read(1, "buy", 2)).then(commit(1)).then(handOver(1)).then(withdraw).then(read(2, "buy", 1)).then(commit(2)).then(giveBack)
      .expect(truth == 3 and returned == 1 and withinLimit and countedOnce).then(read(3, "receive", 1)).fail()
  // 購入が読んだ後に券が戻ると、戻した券も数えて、購入を断る。
  run givenBackBeforeSaleTest =
    init.then(read(1, "buy", 2)).then(commit(1)).then(handOver(1)).then(withdraw).then(read(2, "buy", 1)).then(giveBack).then(commit(2))
      .expect(ops.get(2).state == "refused" and truth == 2)
  // 重なっても、上限に収まれば、どちらも成立する。
  run bothFitTest =
    init.then(read(1, "buy", 1)).then(read(2, "resale", 1)).then(commit(2)).then(commit(1)).expect(truth == 2)
}
