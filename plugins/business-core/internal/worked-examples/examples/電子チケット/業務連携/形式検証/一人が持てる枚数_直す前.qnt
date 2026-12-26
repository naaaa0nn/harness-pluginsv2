// 購入と、譲渡の受け取りと、リセールでの購入が重なっても、一人が上限より多く持たないか（直す前）。
// 確かめる決まり、性質、捨てたものは「一人が持てる枚数.qnt」と同じである。そこから、取り決めを一つずつ外した形を並べる。
//
//   quint run "一人が持てる枚数_直す前.qnt" --step=stepCommitAsRead --invariant=withinLimit
//     → 違反。購入と受け取りが、同じ枚数を読んで両方とも成立し、上限を超える。
//   quint run "一人が持てる枚数_直す前.qnt" --step=stepOneSideOnly --invariant=withinLimit
//     → 違反。一方の業務領域だけが数え直しても、もう一方が読んだまま確定すると、上限を超える。
//   quint run "一人が持てる枚数_直す前.qnt" --step=stepTicketsOnly --invariant=withinLimit
//     → 違反。買った券を渡すまでの間に、もう一度買える。
//   quint run "一人が持てる枚数_直す前.qnt" --step=stepCountTwice --invariant=countedOnce
//     → 違反。一つの購入を、購入としても、渡した券としても数える。
//   quint run "一人が持てる枚数_直す前.qnt" --step=stepCountTwice --invariant=refusedOnlyWhenFull
//     → 違反。二重に数えるので、まだ持てる人を断る。
//   quint run "一人が持てる枚数_直す前.qnt" --step=stepDropFirst --invariant=countedOnce
//     → 違反。売れた購入が、どちらにも数えられない。
//   quint run "一人が持てる枚数_直す前.qnt" --step=stepDropFirst --invariant=withinLimit
//     → 違反。数えられなくなった分だけ、上限を超えて買える。
module holding_limit_before {
  pure val OPS: Set[int] = Set(1, 2, 3)
  pure val LIMIT: int = 2

  // state は、none、read（持っている枚数を読み終え、確定を待つ）、done（成立した）、refused（断られた）。
  type Op = { state: str, way: str, quantity: int }
  var ops: int -> Op
  var tickets: int          // 譲渡と発券の記録で、いま持っている券の枚数
  var pending: int -> int   // 売れたが、まだ券を渡していない購入の枚数。購入ごと
  var truth: int            // 買った枚数と得た枚数から、手放した枚数を引いた、本当の枚数（検査のためだけに持つ）
  var given: int            // 手放した枚数（調べる範囲を閉じるためだけに持つ）
  var needless: bool        // 上限を超えないのに断った（検査のためだけに持つ）

  def held: int = tickets + OPS.fold(0, (sum, i) => sum + pending.get(i))

  action init = all {
    ops' = OPS.mapBy(_ => { state: "none", way: "buy", quantity: 0 }), tickets' = 0, pending' = OPS.mapBy(_ => 0),
    truth' = 0, given' = 0, needless' = false,
  }
  action read(i: int, way: str, n: int): bool = all {
    ops.get(i).state == "none", OPS.forall(j => j < i implies ops.get(j).state != "none"),
    way == "buy" or n == 1, held + n <= LIMIT,
    ops' = ops.set(i, { state: "read", way: way, quantity: n }),
    tickets' = tickets, pending' = pending, truth' = truth, given' = given, needless' = needless,
  }
  action accept(i: int): bool = {
    val o = ops.get(i)
    all {
      ops' = ops.set(i, { ...o, state: "done" }), truth' = truth + o.quantity, given' = given, needless' = needless,
      tickets' = if (o.way == "buy") tickets else tickets + o.quantity,
      pending' = if (o.way == "buy") pending.set(i, o.quantity) else pending,
    }
  }
  action refuse(i: int): bool = all {
    ops' = ops.setBy(i, o => { ...o, state: "refused" }), needless' = (needless or truth + ops.get(i).quantity <= LIMIT),
    tickets' = tickets, pending' = pending, truth' = truth, given' = given,
  }
  // 同じ人の同じ種類を増やす操作は、二つの業務領域を通して一つずつ確定し、その時の枚数を数え直す。
  action commit(i: int): bool = all {
    ops.get(i).state == "read", if (held + ops.get(i).quantity <= LIMIT) accept(i) else refuse(i),
  }
  // 券を渡す。購入の枚数から、券の枚数へ、一度に移す。
  action handOver(i: int): bool = all {
    pending.get(i) > 0, tickets' = tickets + pending.get(i), pending' = pending.set(i, 0),
    ops' = ops, truth' = truth, given' = given, needless' = needless,
  }
  action handOverAny = { nondet i = OPS.oneOf() handOver(i) }
  // 譲るか、リセールで売れるか、取り上げられて、一枚減る。待たせない。
  action giveAway = all {
    tickets > 0, given < 2, tickets' = tickets - 1, truth' = truth - 1, given' = given + 1,
    ops' = ops, pending' = pending, needless' = needless,
  }
  action stutter = all {
    ops' = ops, tickets' = tickets, pending' = pending, truth' = truth, given' = given, needless' = needless,
  }
  action step = stepCommitAsRead

  // 案1：読んだ枚数のまま、数え直さずに確定する。
  action commitAsRead(i: int): bool = all { ops.get(i).state == "read", accept(i) }
  action stepCommitAsRead = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = Set(1, 2).oneOf()
    any { read(i, way, n), commitAsRead(i), handOver(i), giveAway, stutter }
  }
  // 案2：譲渡と発券は確定の時に数え直すが、チケットの購入は、読んだ枚数のまま確定する。
  action commitIssuingOnly(i: int): bool = all {
    ops.get(i).state == "read", if (ops.get(i).way == "buy" or held + ops.get(i).quantity <= LIMIT) accept(i) else refuse(i),
  }
  action stepOneSideOnly = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = Set(1, 2).oneOf()
    any { read(i, way, n), commitIssuingOnly(i), handOver(i), giveAway, stutter }
  }
  // 案3：渡した券だけを数え、まだ券を渡していない購入を数えない。
  action readTicketsOnly(i: int, way: str, n: int): bool = all {
    ops.get(i).state == "none", OPS.forall(j => j < i implies ops.get(j).state != "none"),
    way == "buy" or n == 1, tickets + n <= LIMIT,
    ops' = ops.set(i, { state: "read", way: way, quantity: n }),
    tickets' = tickets, pending' = pending, truth' = truth, given' = given, needless' = needless,
  }
  action commitTicketsOnly(i: int): bool = all {
    ops.get(i).state == "read", if (tickets + ops.get(i).quantity <= LIMIT) accept(i) else refuse(i),
  }
  action stepTicketsOnly = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = Set(1, 2).oneOf()
    any { readTicketsOnly(i, way, n), commitTicketsOnly(i), handOver(i), giveAway, stutter }
  }
  // 案4：券を渡しても、購入の枚数から外さない。
  action handOverKeeping(i: int): bool = all {
    pending.get(i) > 0, tickets < 4, tickets' = tickets + pending.get(i), pending' = pending,
    ops' = ops, truth' = truth, given' = given, needless' = needless,
  }
  action stepCountTwice = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = Set(1, 2).oneOf()
    any { read(i, way, n), commit(i), handOverKeeping(i), giveAway, stutter }
  }
  // 案5：購入の枚数から先に外し、券は後から渡す。外した後に止まると、どちらにも数えない。
  action dropPending(i: int): bool = all {
    pending.get(i) > 0, pending' = pending.set(i, 0),
    tickets' = tickets, ops' = ops, truth' = truth, given' = given, needless' = needless,
  }
  action stepDropFirst = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = Set(1, 2).oneOf()
    any { read(i, way, n), commit(i), dropPending(i), giveAway, stutter }
  }

  val withinLimit = truth <= LIMIT
  val countedOnce = held == truth
  val refusedOnlyWhenFull = not(needless)
}
