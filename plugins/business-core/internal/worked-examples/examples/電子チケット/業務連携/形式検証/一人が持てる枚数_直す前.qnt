// 一人が持てる枚数.qnt の取り決めを、一つずつ変える。step… の名前が、変えた取り決めを表す。結果は、検証の記録.md にある。
module holding_limit_before {
  pure val OPS: Set[int] = Set(1, 2, 3)
  pure val LIMIT: int = 5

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
  // 今の取り決めのまま。
  action stepAsAgreed = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = 1.to(LIMIT).oneOf()
    any { read(i, way, n), commit(i), handOver(i), giveAway, withdraw, giveBack, stutter }
  }
  action step = stepAsAgreed

  // 読んだ枚数のまま、数え直さずに確定する。
  action commitAsRead(i: int): bool = all { ops.get(i).state == "read", accept(i) }
  action stepCommitAsRead = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = 1.to(LIMIT).oneOf()
    any { read(i, way, n), commitAsRead(i), handOver(i), giveAway, withdraw, giveBack, stutter }
  }
  // 譲渡と発券は確定の時に数え直すが、チケットの購入は、読んだ枚数のまま確定する。
  action commitIssuingOnly(i: int): bool = all {
    ops.get(i).state == "read", if (ops.get(i).way == "buy" or held + ops.get(i).quantity <= LIMIT) accept(i) else refuse(i),
  }
  action stepOneSideOnly = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = 1.to(LIMIT).oneOf()
    any { read(i, way, n), commitIssuingOnly(i), handOver(i), giveAway, withdraw, giveBack, stutter }
  }
  // チケットの購入は確定の時に数え直すが、譲渡と発券は、読んだ枚数のまま確定する。
  action commitPurchaseOnly(i: int): bool = all {
    ops.get(i).state == "read", if (ops.get(i).way != "buy" or held + ops.get(i).quantity <= LIMIT) accept(i) else refuse(i),
  }
  action stepOtherSideOnly = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = 1.to(LIMIT).oneOf()
    any { read(i, way, n), commitPurchaseOnly(i), handOver(i), giveAway, withdraw, giveBack, stutter }
  }
  // 渡した券だけを数え、まだ券を渡していない購入を数えない。
  action readTicketsOnly(i: int, way: str, n: int): bool = all {
    ops.get(i).state == "none", OPS.forall(j => j < i implies ops.get(j).state != "none"),
    way == "buy" or n == 1, tickets + n <= LIMIT,
    ops' = ops.set(i, { state: "read", way: way, quantity: n }),
    tickets' = tickets, pending' = pending, truth' = truth, given' = given, taken' = taken, returned' = returned, needless' = needless,
  }
  action commitTicketsOnly(i: int): bool = all {
    ops.get(i).state == "read", if (tickets + ops.get(i).quantity <= LIMIT) accept(i) else refuse(i),
  }
  action stepTicketsOnly = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = 1.to(LIMIT).oneOf()
    any { readTicketsOnly(i, way, n), commitTicketsOnly(i), handOver(i), giveAway, withdraw, giveBack, stutter }
  }
  // 券を渡しても、購入の枚数から外さない。同じ購入の券を何度も渡さないよう、枚数の上で一度だけにする。
  action handOverKeeping(i: int): bool = all {
    pending.get(i) > 0, tickets < 2 * LIMIT, tickets' = tickets + pending.get(i), pending' = pending,
    ops' = ops, truth' = truth, given' = given, taken' = taken, returned' = returned, needless' = needless,
  }
  action stepCountTwice = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = 1.to(LIMIT).oneOf()
    any { read(i, way, n), commit(i), handOverKeeping(i), giveAway, withdraw, giveBack, stutter }
  }
  // 購入の枚数から先に外し、券は後から渡す。外した後に止まると、どちらにも数えない。
  action dropPending(i: int): bool = all {
    pending.get(i) > 0, pending' = pending.set(i, 0),
    tickets' = tickets, ops' = ops, truth' = truth, given' = given, taken' = taken, returned' = returned, needless' = needless,
  }
  action stepDropFirst = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = 1.to(LIMIT).oneOf()
    any { read(i, way, n), commit(i), dropPending(i), giveAway, withdraw, giveBack, stutter }
  }
  // 取り上げが誤りだった券も、上限まで持つ人には戻さない。
  action giveBackWithinLimit = all {
    taken > 0,
    if (held + 1 <= LIMIT) giveBack
    else all { needless' = true, tickets' = tickets, truth' = truth, given' = given, taken' = taken, returned' = returned, ops' = ops, pending' = pending },
  }
  action stepReturnLimited = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = 1.to(LIMIT).oneOf()
    any { read(i, way, n), commit(i), handOver(i), giveAway, withdraw, giveBackWithinLimit, stutter }
  }
  // 戻した券を、持っている枚数に数えない。
  action giveBackUncounted = all {
    taken > 0, tickets' = tickets, truth' = truth + 1, given' = given, taken' = taken - 1, returned' = returned + 1,
    ops' = ops, pending' = pending, needless' = needless,
  }
  action stepReturnUncounted = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = 1.to(LIMIT).oneOf()
    any { read(i, way, n), commit(i), handOver(i), giveAway, withdraw, giveBackUncounted, stutter }
  }

  val withinLimit = truth - returned <= LIMIT
  val countedOnce = held == truth
  val refusedOnlyWhenFull = not(needless)
}
