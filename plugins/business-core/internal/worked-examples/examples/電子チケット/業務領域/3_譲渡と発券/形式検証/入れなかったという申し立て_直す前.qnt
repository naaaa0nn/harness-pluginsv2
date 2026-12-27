// 入れなかったという申し立て.qnt の決まりを、一つずつ変える。plan が、変えた決まりの名前である。asAgreed は、今の決まりと同じに動く。
// 状態、数、性質の意味は、入れなかったという申し立て.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module not_admitted_before {
  type Work = { op: str, right: str, amount: int }   // op は "none"、"refuse"（払わない）、"pay"（払う）、"deadline"（14日を過ぎて決める）
  pure val RIGHTS: Set[str] = Set("grounds", "front")
  pure val SLOTS: Set[int] = Set(1, 2)
  pure val PRICE: int = 3                            // 最初に売れた時の値段
  pure val IDLE: Work = { op: "none", right: "", amount: 0 }
  pure val WORKS: Set[Work] = Set(
    RIGHTS.map(r => { op: "refuse", right: r, amount: 0 }), RIGHTS.map(r => { op: "deadline", right: r, amount: 0 }),
    tuples(RIGHTS, Set(1, 2)).map(((r, n)) => { op: "pay", right: r, amount: n })
  ).flatten()

  var plan: str                  // 変えた決まり
  var entered: bool              // 持ち主が、同じ券で一度でも入った。途中で変わらない
  var claims: str -> str         // 申し立て。"none"、"open"（答えていない）、"owed"（払うと決まり、額を待つ）、"refused"、"paid"
  var overdue: Set[str]          // 14日目が終わった申し立て
  var works: int -> Work         // 読んで、まだ確定していない答え
  var payments: str -> List[int] // 払う記録
  var decided: str -> int        // 払うと決めた額。-1 は、まだ無い（検査のためだけに持つ）
  var first: str -> str          // 初めに伝えた答え。"" は、まだ無い（検査のためだけに持つ）
  var turnedAway: bool           // 申し立てを受け付けなかった（検査のためだけに持つ）
  var lateRefusal: bool          // 14日目が終わった後に、払わないと決めた（検査のためだけに持つ）
  var byRule: bool               // 一度でも入った人の額が、人が決めずに決まった（検査のためだけに持つ）

  action init = { nondet e = Set(true, false).oneOf() nondet p = PLANS.oneOf() initWith(e, p) }
  action initWith(e: bool, p: str): bool = all {
    plan' = p, entered' = e, claims' = RIGHTS.mapBy(_ => "none"), overdue' = Set(), works' = SLOTS.mapBy(_ => IDLE), payments' = RIGHTS.mapBy(_ => []),
    decided' = RIGHTS.mapBy(_ => -1), first' = RIGHTS.mapBy(_ => ""), turnedAway' = false, lateRefusal' = false, byRule' = false,
  }
  action keepAnswers = all { payments' = payments, decided' = decided, first' = first, lateRefusal' = lateRefusal, byRule' = byRule }
  def paidSoFar: int = RIGHTS.fold(0, (sum, r) => sum + payments.get(r).foldl(0, (a, n) => a + n))
  // 一度も入っていない人には、最初の値段との差を払う。
  def rest: int = if (paidSoFar >= PRICE) 0 else PRICE - paidSoFar

  // 持ち主が、使えなかった権利を一つ示して申し立てる。同じ券で入っていても、受ける。
  action claim(r: str): bool = {
    val taken = (plan != "refuseEntered" or not(entered)) and (plan != "oncePerTicket" or RIGHTS.forall(x => claims.get(x) == "none"))
    all {
      claims.get(r) == "none", claims' = if (taken) claims.set(r, "open") else claims, turnedAway' = (turnedAway or not(taken)),
      plan' = plan, entered' = entered, overdue' = overdue, works' = works, keepAnswers,
    }
  }
  action passDay(r: str): bool = all {
    claims.get(r) == "open", not(overdue.contains(r)), overdue' = overdue.union(Set(r)), plan' = plan, entered' = entered, claims' = claims, works' = works, turnedAway' = turnedAway, keepAnswers,
  }
  // その答えを確定してよいか。14日目が終わった後に代表ができるのは、一度でも入った人の額を決めることだけである。
  def allowed(w: Work): bool = {
    val st = claims.get(w.right)
    val late = overdue.contains(w.right) and plan != "lateRefusal"
    if (w.op == "deadline") st == "open" and overdue.contains(w.right)
    else if (w.op == "refuse") st == "open" and not(late)
    else st == "owed" or st == "open" and not(late)
  }
  action read(s: int, w: Work): bool = all {
    works.get(s) == IDLE, allowed(w), works' = works.set(s, w), plan' = plan, entered' = entered, claims' = claims, overdue' = overdue, turnedAway' = turnedAway, keepAnswers,
  }
  // 答えと、払う記録を、一緒に確定する。
  action commit(s: int): bool = {
    val w = works.get(s)
    val r = w.right
    val ok = w != IDLE and (plan == "asRead" or allowed(w))
    val waits = w.op == "deadline" and entered and plan != "autoAmount"
    val says = if (w.op == "refuse") "refused" else if (waits) (if (plan == "endsAtDeadline") "paid" else "owed") else "paid"
    val amount = if (entered) (if (w.op == "deadline") PRICE else w.amount) else rest
    val pays = ok and w.op != "refuse" and not(waits)
    all {
      w != IDLE, works' = works.set(s, IDLE), plan' = plan, entered' = entered, overdue' = overdue, turnedAway' = turnedAway,
      claims' = if (ok) claims.set(r, says) else claims,
      payments' = if (pays and plan != "paySeparately") payments.setBy(r, l => l.append(amount)) else payments,
      decided' = if (pays) decided.set(r, amount) else decided,
      first' = if (ok and first.get(r) == "") first.set(r, if (w.op == "refuse") "refused" else "pays") else first,
      lateRefusal' = (lateRefusal or (ok and w.op == "refuse" and overdue.contains(r))),
      byRule' = (byRule or (pays and entered and w.op == "deadline")),
    }
  }
  action stop(s: int): bool = all {
    works.get(s) != IDLE, works' = works.set(s, IDLE), plan' = plan, entered' = entered, claims' = claims, overdue' = overdue, turnedAway' = turnedAway, keepAnswers,
  }
  // 払う記録を、後から別に書く。その前に止まることがある。paySeparately だけで起きる。
  action payLater(r: str): bool = all {
    plan == "paySeparately", decided.get(r) >= 0, payments.get(r) == [], payments' = payments.set(r, [decided.get(r)]),
    plan' = plan, entered' = entered, claims' = claims, overdue' = overdue, works' = works, turnedAway' = turnedAway, decided' = decided, first' = first, lateRefusal' = lateRefusal, byRule' = byRule,
  }
  action step = any {
    { nondet r = RIGHTS.oneOf() claim(r) },
    { nondet r = RIGHTS.oneOf() passDay(r) },
    { nondet s = SLOTS.oneOf() nondet w = WORKS.oneOf() read(s, w) },
    { nondet s = SLOTS.oneOf() commit(s) },
    { nondet s = SLOTS.oneOf() stop(s) },
    { nondet r = RIGHTS.oneOf() payLater(r) },
  }

  val everyoneCanClaim = not(turnedAway)
  val paidOnce = RIGHTS.forall(r => payments.get(r).length() <= 1)
  val answerStays = RIGHTS.forall(r => and { first.get(r) == "refused" implies claims.get(r) == "refused", first.get(r) == "pays" implies Set("owed", "paid").contains(claims.get(r)) })
  // 払うと決めて終えたら、その額の払う記録がある。
  val decidedIsPaid = RIGHTS.forall(r => decided.get(r) >= 0 implies payments.get(r) == [decided.get(r)])
  val noLateRefusal = not(lateRefusal)
  // 払うと伝えた申し立ては、額が決まるまで終わらない。
  val neverEndsWithoutAmount = RIGHTS.forall(r => claims.get(r) == "paid" implies decided.get(r) >= 0)
  val amountByPerson = not(byRule)

  // 変えた決まり。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "refuseEntered", "oncePerTicket", "asRead", "paySeparately", "lateRefusal", "endsAtDeadline", "autoAmount")
  action stepAsAgreed = all { plan == "asAgreed", step }                  // 決まりを変えない。どの性質も通る
  action stepRefuseEntered = all { plan == "refuseEntered", step }        // 同じ券で一度でも入った人の申し立てを、受けない
  action stepOncePerTicket = all { plan == "oncePerTicket", step }        // 申し立てを、一枚の券に一度だけにする
  action stepAsRead = all { plan == "asRead", step }                      // 答えを確定する時に、確かめ直さない
  action stepPaySeparately = all { plan == "paySeparately", step }        // 答えと払う記録を、別々に確定する
  action stepLateRefusal = all { plan == "lateRefusal", step }            // 14日目が終わった後も、払わないと答えられる
  action stepEndsAtDeadline = all { plan == "endsAtDeadline", step }      // 14日目が終わったら、額の無いまま終わらせる
  action stepAutoAmount = all { plan == "autoAmount", step }              // 14日目が終わったら、額も自動で決める
}
