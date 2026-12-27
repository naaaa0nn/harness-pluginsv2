// 中止で使えなかった分の返金.qnt の決まりを、一つずつ変える。plan が、変えた決まりの名前である。asAgreed は、今の決まりと同じに動く。
// 状態、数、性質の意味は、中止で使えなかった分の返金.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module partial_refund_before {
  type Work = { op: str, tickets: Set[int], amount: int }   // op は "none"、"batch"（まとめて決める）、"fix"（個別に直す）、"claim"（入れなかった申し立てに払う）、"full"（全額を返す）
  pure val TICKETS: Set[int] = Set(1, 2)
  pure val SLOTS: Set[int] = Set(1, 2)
  pure val PRICE: int = 3                       // 最初に売れた時の値段
  pure val AMOUNTS: Set[int] = 0.to(PRICE)      // 代表が決めうる額。0円は、返さないと決めたことである
  pure val IDLE: Work = { op: "none", tickets: Set(), amount: 0 }
  pure val WORKS: Set[Work] = Set(
    tuples(TICKETS.powerset().exclude(Set(Set())), AMOUNTS).map(((ts, n)) => { op: "batch", tickets: ts, amount: n }),
    tuples(TICKETS, Set(1, 2, 3)).map(((t, n)) => { op: "fix", tickets: Set(t), amount: n }),
    tuples(TICKETS, Set(1, 3)).map(((t, n)) => { op: "claim", tickets: Set(t), amount: n }),
    TICKETS.map(t => { op: "full", tickets: Set(t), amount: 0 })
  ).flatten()

  var plan: str                  // 変えた決まり
  var paid: int                  // 代金を払った人が払った額
  var same: bool                 // 代金を払った人と、いまの持ち主が同じ
  var allLost: Set[int]          // ほかの日も中止になり、一度も使われず、どの権利も使えなくなった券
  var decided: int -> int        // 一部の返金として決めた額。-1 は、まだ決めていない
  var partial: int -> int        // 一部の返金として渡した額の合計
  var claimed: int -> int        // 申し立てに払った額。-1 は、払っていない
  var full: int -> int           // 全額の返金として返した額。-1 は、まだ返していない
  var told: Set[int]             // 額が決まったと知らせた券
  var finished: bool             // この中止の返金を終えた
  var works: int -> Work         // 読んで、まだ確定していない処理
  var lowered: bool              // 決めた額が下がった（検査のためだけに持つ）
  var byRule: bool               // 額が、人が決めずに決まった（検査のためだけに持つ）

  action init = { nondet p = Set(2, PRICE).oneOf() nondet s = Set(true, false).oneOf() nondet w = PLANS.oneOf() initWith(p, s, w) }
  action initWith(p: int, s: bool, w: str): bool = all {
    plan' = w, paid' = p, same' = s, allLost' = Set(), decided' = TICKETS.mapBy(_ => -1), partial' = TICKETS.mapBy(_ => 0), claimed' = TICKETS.mapBy(_ => -1),
    full' = TICKETS.mapBy(_ => -1), told' = Set(), finished' = false, works' = SLOTS.mapBy(_ => IDLE), lowered' = false, byRule' = false,
  }
  action keepWorld = all { plan' = plan, paid' = paid, same' = same }
  action keepMoney = all { decided' = decided, partial' = partial, claimed' = claimed, full' = full, told' = told, lowered' = lowered, byRule' = byRule }

  pure def plus(n: int): int = if (n < 0) 0 else n
  // 代金を払った人と、持ち主が、その券で受け取った合計。別の人なら、足さない。
  def gotPayer(t: int): int = partial.get(t) + plus(full.get(t)) + (if (same) plus(claimed.get(t)) else 0)
  def gotHolder(t: int): int = plus(claimed.get(t)) + (if (same) partial.get(t) + plus(full.get(t)) else 0)
  def open(t: int): bool = not(allLost.contains(t)) and full.get(t) == -1

  // その券について、いま確定してよいか。上限は、確定する時に、同じ人が受け取った額から見る。
  def fits(w: Work, t: int): bool =
    if (w.op == "batch") open(t) and decided.get(t) == -1 and gotPayer(t) + w.amount <= PRICE
    else if (w.op == "fix") open(t) and decided.get(t) >= 0 and w.amount > decided.get(t) and gotPayer(t) + w.amount - decided.get(t) <= PRICE
    else if (w.op == "claim") claimed.get(t) == -1 and gotHolder(t) + w.amount <= PRICE
    else allLost.contains(t) and full.get(t) == -1
  def fitsAs(w: Work, t: int): bool = or {
    fits(w, t),
    plan == "batchAsRead" and w.op == "batch" and open(t) and gotPayer(t) + w.amount - plus(decided.get(t)) <= PRICE,
    plan == "limitAsRead" and w.op == "batch" and open(t) and decided.get(t) == -1,
    plan == "claimIgnoresRefund" and w.op == "claim" and claimed.get(t) == -1,
    plan == "canLower" and w.op == "fix" and open(t) and decided.get(t) >= 0 and w.amount < decided.get(t),
  }

  action read(s: int, w: Work): bool = all {
    works.get(s) == IDLE, not(finished), w.tickets.forall(t => fits(w, t) or fitsAs(w, t) and w.op == "fix"), works' = works.set(s, w), allLost' = allLost, finished' = finished, keepWorld, keepMoney,
  }
  // まとめて決めた時は、確定できる券だけを確定し、残りは「まだ決めていない」のまま残す。
  action commit(s: int): bool = {
    val w = works.get(s)
    val ok = w.tickets.filter(t => fitsAs(w, t))
    all {
      w != IDLE, works' = works.set(s, IDLE), allLost' = allLost, finished' = finished, keepWorld,
      decided' = decided.keys().mapBy(t => if (ok.contains(t) and (w.op == "batch" or w.op == "fix")) w.amount else decided.get(t)),
      partial' = partial.keys().mapBy(t => if (not(ok.contains(t))) partial.get(t) else if (w.op == "batch") partial.get(t) + w.amount
        else if (w.op == "fix") partial.get(t) + (if (plan == "fixAddsWhole") w.amount else w.amount - decided.get(t)) else partial.get(t)),
      claimed' = claimed.keys().mapBy(t => if (ok.contains(t) and w.op == "claim") w.amount else claimed.get(t)),
      full' = full.keys().mapBy(t => if (ok.contains(t) and w.op == "full") plus(paid - (if (plan == "fullIgnoresPartial") gotPayer(t) - partial.get(t) else gotPayer(t))) else full.get(t)),
      told' = told.union(if (w.op == "claim") Set() else if (plan == "tellAll") w.tickets else ok),
      lowered' = (lowered or ok.exists(t => decided.get(t) >= 0 and (w.op == "batch" or w.op == "fix") and w.amount < decided.get(t))), byRule' = byRule,
    }
  }
  action stop(s: int): bool = all { works.get(s) != IDLE, works' = works.set(s, IDLE), allLost' = allLost, finished' = finished, keepWorld, keepMoney }
  // ほかの日も中止になる。使われた券では起きない。
  action loseRest(t: int): bool = all { open(t), not(finished), allLost' = allLost.union(Set(t)), finished' = finished, works' = works, keepWorld, keepMoney }
  def left: Set[int] = TICKETS.filter(t => if (allLost.contains(t)) full.get(t) == -1 else decided.get(t) == -1)
  // 残りが無くなった時だけ、この中止の返金を終える。
  action finish = all { not(finished), left == Set() or plan == "finishEarly", finished' = true, allLost' = allLost, works' = works, keepWorld, keepMoney }
  // 残った券の額を、人が決めずに埋める。autoFill だけで起きる。
  action fillRest = all {
    plan == "autoFill", left.exists(t => open(t)), decided' = decided.keys().mapBy(t => if (left.contains(t) and open(t)) 0 else decided.get(t)), byRule' = true,
    partial' = partial, claimed' = claimed, full' = full, told' = told, lowered' = lowered, allLost' = allLost, finished' = finished, works' = works, keepWorld,
  }
  action step = any {
    { nondet s = SLOTS.oneOf() nondet w = WORKS.oneOf() read(s, w) },
    { nondet s = SLOTS.oneOf() commit(s) },
    { nondet s = SLOTS.oneOf() stop(s) },
    { nondet t = TICKETS.oneOf() loseRest(t) },
    finish, fillRest,
  }

  // 渡した一部の返金の合計は、決めた額と同じである。二度渡すと、違ってくる。
  val paidAsDecided = TICKETS.forall(t => partial.get(t) == plus(decided.get(t)))
  // 同じ人が、一枚の券で受け取る合計は、最初の値段を超えない。
  val neverOverPrice = TICKETS.forall(t => gotPayer(t) <= PRICE and gotHolder(t) <= PRICE)
  val neverLowered = not(lowered)
  // 額が決まったと知らせた券は、本当に決まっている。
  val toldIsDecided = told.forall(t => decided.get(t) >= 0 or full.get(t) >= 0)
  // 決めていない券を残したまま、終わらせない。
  val neverEndsUndecided = finished implies left == Set()
  // どの権利も使えなくなって全額を返す時は、先に返した一部と合わせて、払った額になる。その人が受け取る合計は、払った額より少なくならない。
  val fullTopsUp = TICKETS.forall(t => and { full.get(t) > 0 implies partial.get(t) + full.get(t) <= paid, full.get(t) >= 0 implies gotPayer(t) >= paid })
  val amountByPerson = not(byRule)

  // 変えた決まり。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "batchAsRead", "limitAsRead", "claimIgnoresRefund", "fixAddsWhole", "canLower", "tellAll", "finishEarly", "fullIgnoresPartial", "autoFill")
  action stepAsAgreed = all { plan == "asAgreed", step }                      // 決まりを変えない。どの性質も通る
  action stepBatchAsRead = all { plan == "batchAsRead", step }                // まとめて決める時に、もう決めた券かを確かめ直さない
  action stepLimitAsRead = all { plan == "limitAsRead", step }                // まとめて決める時に、上限を確かめ直さない
  action stepClaimIgnoresRefund = all { plan == "claimIgnoresRefund", step }  // 申し立てに払う時に、先に返した分を見ない
  action stepFixAddsWhole = all { plan == "fixAddsWhole", step }              // 個別に直す時に、差でなく全額を足す
  action stepCanLower = all { plan == "canLower", step }                      // 決めた額を、後から下げられる
  action stepTellAll = all { plan == "tellAll", step }                        // 確定できなかった券にも、決まったと知らせる
  action stepFinishEarly = all { plan == "finishEarly", step }                // 決めていない券が残っていても、終える
  action stepFullIgnoresPartial = all { plan == "fullIgnoresPartial", step }  // 全額を返す時に、先に返した一部を引かない
  action stepAutoFill = all { plan == "autoFill", step }                      // 残った券の額を、人が決めずに埋める
}
