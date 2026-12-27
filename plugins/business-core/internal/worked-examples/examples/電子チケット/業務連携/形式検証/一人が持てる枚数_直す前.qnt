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
  var late: int         // 購入は成立したが、まだ券にしていない枚数
  var plan: str         // 変えた取り決め。初めに一つ選び、変えない

  action init = {
    nondet p = PLANS.oneOf()
    all { ops' = OPS.mapBy(_ => { state: "none", way: "buy", quantity: 0 }), tickets' = 0, truth' = 0, given' = 0, needless' = false, late' = 0, plan' = p }
  }
  action read(i: int, way: str, n: int): bool = all {
    ops.get(i).state == "none", OPS.forall(j => j < i implies ops.get(j).state != "none"), way == "buy" or n == 1, tickets + n <= LIMIT,
    ops' = ops.set(i, { state: "read", way: way, quantity: n }), tickets' = tickets, truth' = truth, given' = given, needless' = needless, late' = late, plan' = plan,
  }
  // 同じ人の同じ種類を増やす操作は、二つの業務領域を通して一つずつ確定し、その時の枚数を数え直す。買った券は、購入の成立と同時に、その人の券になる。
  action commit(i: int): bool = {
    val o = ops.get(i)
    val ok = plan == "commitAsRead" or (plan == "issuingOnly" and o.way == "buy") or (plan == "purchaseOnly" and o.way != "buy") or tickets + o.quantity <= LIMIT
    val later = plan == "ticketLater" and ok and o.way == "buy"
    all {
      o.state == "read", ops' = ops.set(i, { ...o, state: if (ok) "done" else "refused" }),
      tickets' = if (ok and not(later)) tickets + o.quantity else tickets, truth' = if (ok) truth + o.quantity else truth,
      given' = given, needless' = (needless or (not(ok) and truth + o.quantity <= LIMIT)), late' = if (later) late + o.quantity else late, plan' = plan,
    }
  }
  // 譲るか、リセールで売れて、一枚減る。待たせない。
  action giveAway = all {
    tickets > 0, given < 2, tickets' = tickets - 1, truth' = truth - 1, given' = given + 1, ops' = ops, needless' = needless, late' = late, plan' = plan,
  }
  // 後から、買った分を券にする。
  action issueLate = all { late > 0, tickets' = tickets + late, late' = 0, truth' = truth, given' = given, ops' = ops, needless' = needless, plan' = plan }
  action stutter = all { ops' = ops, tickets' = tickets, truth' = truth, given' = given, needless' = needless, late' = late, plan' = plan }
  action step = {
    nondet i = OPS.oneOf()
    nondet way = Set("buy", "receive", "resale").oneOf()
    nondet n = 1.to(LIMIT).oneOf()
    any { read(i, way, n), commit(i), giveAway, issueLate, stutter }
  }

  val withinLimit = truth <= LIMIT
  val countedOnce = tickets == truth
  val refusedOnlyWhenFull = not(needless)

  // 変えた取り決め。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "commitAsRead", "issuingOnly", "purchaseOnly", "ticketLater")
  action stepAsAgreed = all { plan == "asAgreed", step }          // 取り決めを変えない。どの性質も通る
  action stepCommitAsRead = all { plan == "commitAsRead", step }  // 読んだ枚数のまま、数え直さずに確定する
  action stepOneSideOnly = all { plan == "issuingOnly", step }    // 譲渡と発券だけが、数え直す
  action stepOtherSideOnly = all { plan == "purchaseOnly", step } // チケットの購入だけが、数え直す
  action stepTicketLater = all { plan == "ticketLater", step }    // 購入が成立した後で、券にする
}
