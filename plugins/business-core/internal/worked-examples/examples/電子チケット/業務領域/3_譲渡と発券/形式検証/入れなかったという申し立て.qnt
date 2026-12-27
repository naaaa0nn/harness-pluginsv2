// 入れなかったという申し立てが、失われず、二度払われず、決めた額のとおりに払われるか。
// 確かめる決まりと、性質の名前：
//   入れなかったという申し立てに答える（業務知識）       everyoneCanClaim、decidedIsPaid、amountByPerson
//   将来の義務（業務知識。14日の期限）                     noLateRefusal、neverEndsWithoutAmount、everyClaimEnds
//   BDD-TICKET-ISSUING-041（永続化。答えが重なる）         paidOnce、answerStays
//
// 額が正しいかは調べない。使えなかった事情は一件ごとに違い、主催者の代表が決めるからである。
// 答える処理は、読む一歩と確定する一歩に分けた。間に、別の答えも、期限の処理も確定できる。
// 捨てたもの：10月31日の受け付けの期限、中止の返金、だれが持ち主か。券は一枚、権利は二つ、額は1か2である。
//
//   quint verify "入れなかったという申し立て.qnt" --backend=tlc --invariants everyoneCanClaim paidOnce answerStays decidedIsPaid noLateRefusal neverEndsWithoutAmount amountByPerson
//   quint verify "入れなかったという申し立て.qnt" --backend=tlc --temporal everyClaimEnds
//   quint test "入れなかったという申し立て.qnt"
module not_admitted {
  type Work = { op: str, right: str, amount: int }   // op は "none"、"refuse"（払わない）、"pay"（払う）、"deadline"（14日を過ぎて決める）
  pure val RIGHTS: Set[str] = Set("grounds", "front")
  pure val SLOTS: Set[int] = Set(1, 2)
  pure val PRICE: int = 3                            // 最初に売れた時の値段
  pure val IDLE: Work = { op: "none", right: "", amount: 0 }
  pure val WORKS: Set[Work] = Set(
    RIGHTS.map(r => { op: "refuse", right: r, amount: 0 }), RIGHTS.map(r => { op: "deadline", right: r, amount: 0 }),
    tuples(RIGHTS, Set(1, 2)).map(((r, n)) => { op: "pay", right: r, amount: n })
  ).flatten()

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

  action init = { nondet e = Set(true, false).oneOf() initWith(e) }
  action initWith(e: bool): bool = all {
    entered' = e, claims' = RIGHTS.mapBy(_ => "none"), overdue' = Set(), works' = SLOTS.mapBy(_ => IDLE), payments' = RIGHTS.mapBy(_ => []),
    decided' = RIGHTS.mapBy(_ => -1), first' = RIGHTS.mapBy(_ => ""), turnedAway' = false, lateRefusal' = false, byRule' = false,
  }
  action keepAnswers = all { payments' = payments, decided' = decided, first' = first, lateRefusal' = lateRefusal, byRule' = byRule }
  def paidSoFar: int = RIGHTS.fold(0, (sum, r) => sum + payments.get(r).foldl(0, (a, n) => a + n))
  // 一度も入っていない人には、最初の値段との差を払う。
  def rest: int = if (paidSoFar >= PRICE) 0 else PRICE - paidSoFar

  // 持ち主が、使えなかった権利を一つ示して申し立てる。同じ券で入っていても、受ける。
  action claim(r: str): bool = {
    val taken = true
    all {
      claims.get(r) == "none", claims' = if (taken) claims.set(r, "open") else claims, turnedAway' = (turnedAway or not(taken)),
      entered' = entered, overdue' = overdue, works' = works, keepAnswers,
    }
  }
  action passDay(r: str): bool = all {
    claims.get(r) == "open", not(overdue.contains(r)), overdue' = overdue.union(Set(r)), entered' = entered, claims' = claims, works' = works, turnedAway' = turnedAway, keepAnswers,
  }
  // その答えを確定してよいか。14日目が終わった後に代表ができるのは、一度でも入った人の額を決めることだけである。
  def allowed(w: Work): bool = {
    val st = claims.get(w.right)
    val late = overdue.contains(w.right)
    if (w.op == "deadline") st == "open" and overdue.contains(w.right)
    else if (w.op == "refuse") st == "open" and not(late)
    else st == "owed" or st == "open" and not(late)
  }
  action read(s: int, w: Work): bool = all {
    works.get(s) == IDLE, allowed(w), works' = works.set(s, w), entered' = entered, claims' = claims, overdue' = overdue, turnedAway' = turnedAway, keepAnswers,
  }
  // 答えと、払う記録を、一緒に確定する。
  action commit(s: int): bool = {
    val w = works.get(s)
    val r = w.right
    val ok = w != IDLE and allowed(w)
    val waits = w.op == "deadline" and entered
    val says = if (w.op == "refuse") "refused" else if (waits) "owed" else "paid"
    val amount = if (entered) (if (w.op == "deadline") PRICE else w.amount) else rest
    val pays = ok and w.op != "refuse" and not(waits)
    all {
      w != IDLE, works' = works.set(s, IDLE), entered' = entered, overdue' = overdue, turnedAway' = turnedAway,
      claims' = if (ok) claims.set(r, says) else claims,
      payments' = if (pays) payments.setBy(r, l => l.append(amount)) else payments,
      decided' = if (pays) decided.set(r, amount) else decided,
      first' = if (ok and first.get(r) == "") first.set(r, if (w.op == "refuse") "refused" else "pays") else first,
      lateRefusal' = (lateRefusal or (ok and w.op == "refuse" and overdue.contains(r))),
      byRule' = (byRule or (pays and entered and w.op == "deadline")),
    }
  }
  action stop(s: int): bool = all {
    works.get(s) != IDLE, works' = works.set(s, IDLE), entered' = entered, claims' = claims, overdue' = overdue, turnedAway' = turnedAway, keepAnswers,
  }
  // 期限の処理か代表が、答えの要る申し立てを、一件ずつ終わらせる。
  def waiting: Set[str] = RIGHTS.filter(r => claims.get(r) == "owed" or claims.get(r) == "open" and overdue.contains(r))
  action endOne(r: str): bool = {
    val waits = claims.get(r) == "open" and entered
    val amount = if (entered) 1 else rest
    all {
      claims' = claims.set(r, if (waits) "owed" else "paid"), payments' = if (waits) payments else payments.setBy(r, l => l.append(amount)),
      decided' = if (waits) decided else decided.set(r, amount), first' = if (first.get(r) == "") first.set(r, "pays") else first,
      entered' = entered, overdue' = overdue, works' = works, turnedAway' = turnedAway, lateRefusal' = lateRefusal, byRule' = byRule,
    }
  }
  action answerNow = all { waiting != Set(), nondet r = waiting.oneOf() endOne(r) }
  action stutter = all { entered' = entered, claims' = claims, overdue' = overdue, works' = works, turnedAway' = turnedAway, keepAnswers }
  action step = any {
    { nondet r = RIGHTS.oneOf() claim(r) },
    { nondet r = RIGHTS.oneOf() passDay(r) },
    { nondet s = SLOTS.oneOf() nondet w = WORKS.oneOf() read(s, w) },
    { nondet s = SLOTS.oneOf() commit(s) },
    { nondet s = SLOTS.oneOf() stop(s) },
    answerNow, stutter,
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
  // 代表がいつか額を決め、14日目がいつか終わり、期限の処理がいつか動くなら、どの申し立ても終わる。
  temporal days = and { weakFair(passDay("grounds"), overdue), weakFair(passDay("front"), overdue) }
  temporal allEnd = always(RIGHTS.forall(r => claims.get(r) == "open") implies eventually(RIGHTS.forall(r => Set("refused", "paid").contains(claims.get(r)))))
  temporal everyClaimEnds = (days and weakFair(answerNow, claims)) implies allEnd
  temporal endsWithoutAnswering = days implies allEnd

  // 前件に届く例
  action does(s: int, o: str, r: str, n: int): bool = read(s, { op: o, right: r, amount: n })
  // BDD-TICKET-ISSUING-039：会場に入った人が、前方エリアに入れなかったと申し立て、代表が額を決める。
  run enteredHolderTest = initWith(true).then(claim("front")).then(does(1, "pay", "front", 2)).then(commit(1)).expect(payments.get("front") == [2] and claims.get("front") == "paid")
  // BDD-TICKET-ISSUING-030：一度も入っていない人には、最初の値段になるまで払う。
  run neverEnteredTest = initWith(false).then(claim("front")).then(does(1, "pay", "front", 1)).then(commit(1)).expect(payments.get("front") == [PRICE])
  // 払わないと決めた申し立ては、払わずに終わる。
  run refusedTest = initWith(true).then(claim("front")).then(does(1, "refuse", "front", 0)).then(commit(1)).expect(payments.get("front") == [] and claims.get("front") == "refused")
  // 別の権利も、別に申し立てられる。
  run bothRightsTest = initWith(true).then(claim("front")).then(does(1, "refuse", "front", 0)).then(commit(1)).then(claim("grounds")).expect(claims.get("grounds") == "open" and not(turnedAway))
  // BDD-TICKET-ISSUING-040：14日目が終わると、払うことだけが決まり、額を待つ。払わないとは、もう答えられない。
  run overdueWaitsTest =
    initWith(true).then(claim("front")).then(does(1, "refuse", "front", 0)).then(passDay("front")).then(does(2, "deadline", "front", 0)).then(commit(2)).then(commit(1))
      .expect(claims.get("front") == "owed" and payments.get("front") == []).then(does(1, "pay", "front", 1)).then(commit(1)).expect(payments.get("front") == [1] and claims.get("front") == "paid")
  // BDD-TICKET-ISSUING-041：二つの答えが、どちらも「まだ答えていない」と読む。先に確定した額だけを払う。
  run twoAnswersTest = initWith(true).then(claim("front")).then(does(1, "pay", "front", 2)).then(does(2, "pay", "front", 1)).then(commit(1)).then(commit(2)).expect(payments.get("front") == [2])
}
