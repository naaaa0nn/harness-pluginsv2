// 14日の期限の確定と、中止の返金の処理が、遅れて動くか、二度動いても、扱いは一つに決まり、お金を渡す記録は一件だけか。設計の手順をすべて守る場合。
// 確かめる失敗：ソフトウェアアーキテクチャの FAIL-9。破れうる業務の決まりと、性質の名前：
//   RULE-12「答えは一度だけで、後から出た答えでは変えない」                      answerStays、noLateAnswer、toldIsFinal
//   RULE-11「誤りなら、最初に売れた時の値段になる額を払う」                      paidOnce
//   RULE-10「中止の代金は、払った額を一度だけ返す」                              refundedOnce
//   RULE-10、RULE-11「同じ人が同じ券で受け取る合計は、どちらが先でも同じ額になる」   sameTotal
//
// 業務の決まりに無く、設計にあるもの：10分ごとに起動して重なりうる二つの処理、期限から遅れて動く確定、途中での停止、答えの送り直しと、画面へ返す応答。
// 捨てたもの：日付、申し立ての種類、顔写真の削除。申し立ては一件で、通れば払う記録を一件残すとした。返金は、同じ券の一件とした。最初に売れた時の値段は2、代金を払った人が払った額は1か2で、その人が持ち主である場合と、別の人である場合を試す。
// 行をロックした処理は、読んでから確定するまでを一歩にした。ロックしない案だけ、読むことと書くことを別の一歩に分けた。
//
//   quint verify "期限の確定と返金.qnt" --backend=tlc --invariants answerStays noLateAnswer toldIsFinal paidOnce refundedOnce sameTotal → 違反なし
//   quint test "期限の確定と返金.qnt" → 答えと確定と返金が最後まで終わる例と、二度動く例、遅れる例
module deadline_and_refund {
  type Rules = {
    locks: bool,           // 行をロックし、確定する時点で、まだ決まっていないことを確かめる
    refusesLate: bool,     // 14日目が終わった後の答えは、確定の処理がまだでも受け付けない
    paidTogether: bool,    // 扱いと、払う記録を、一つのトランザクションで確定する
    recordedFirst: bool,   // 期限を見る前に、すでに決まった扱いがあれば、それを返す
    deductsPayout: bool,   // 中止の代金から、同じ人へ先に払った償いを引く
  }
  pure val DESIGN: Rules = { locks: true, refusesLate: true, paidTogether: true, recordedFirst: true, deductsPayout: true }
  pure val RUNS: Set[int] = Set(1, 2)
  pure val FIRST_PRICE = 2     // 最初に売れた時の値段
  pure val IDLE = -1           // 読んでいない

  var price: int               // 代金を払った人が払った額
  var samePerson: bool         // 代金を払った人が、償いを受ける持ち主でもある

  var over: bool               // 14日目が終わった
  var answer: str              // 残っている扱い。"" はまだ無い。upheld（榊が認めた）、rejected（榊が認めない）、auto（期限で申し立てのとおり）
  var firstAnswer: str         // 初めに決まった扱い。確かめるためだけに置く
  var lateAnswer: bool         // 期限の後に、榊の答えを確定した。確かめるためだけに置く
  var payouts: int             // 申し立てが通って払う記録の件数
  var refunds: int             // 中止の返金の記録の件数。引いて0円になっても、一件残す
  var paidOut: int             // 償いとして払う額の合計
  var refunded: int            // 中止で返す額の合計
  var sent: Set[str]           // 本部へ向かう榊の答え。遅れても、二度届いてもよい
  var told: Set[str]           // 榊の画面へ返した扱い。overdue は「期限を過ぎたので受け付けない」
  var closing: int -> int      // 確定の処理が「まだ答えていない」と読んだ時に、返してあった額
  var refunding: int -> int    // 返金の処理が「まだ返していない」と読んだ時に、払ってあった額
  var answering: str           // 答えの処理が「まだ答えていない」と読み、まだ書いていない答え
  var answeringSaw: int        // その時に、返してあった額

  action init = {
    nondet p = Set(1, 2).oneOf()
    nondet same = Set(true, false).oneOf()
    initWith(p, same)
  }
  action initWith(p: int, same: bool): bool = all {
    price' = p, samePerson' = same, paidOut' = 0, refunded' = 0, answeringSaw' = IDLE,
    over' = false, answer' = "", firstAnswer' = "", lateAnswer' = false, payouts' = 0, refunds' = 0, sent' = Set(), told' = Set(),
    closing' = RUNS.mapBy(_ => IDLE), refunding' = RUNS.mapBy(_ => IDLE), answering' = "",
  }
  action keepClaim = all { answer' = answer, firstAnswer' = firstAnswer, lateAnswer' = lateAnswer, payouts' = payouts, paidOut' = paidOut }
  action keepRuns = all { closing' = closing, answering' = answering, answeringSaw' = answeringSaw }
  action keepRefund = all { refunds' = refunds, refunded' = refunded, refunding' = refunding }
  action keepPost = all { over' = over, sent' = sent, price' = price, samePerson' = samePerson }

  // 後から渡すほうから、同じ人へ先に渡した額を引く。0円を下回っても、取り戻さない。
  def rest(amount: int, before: int): int =
    if (not(samePerson)) amount else if (before >= amount) 0 else amount - before
  // 扱いを書く。通れば、払う記録を一件残す。saw は、読んだ時に返してあった額である。
  action settle(says: str, saw: int): bool = all {
    answer' = says, firstAnswer' = if (firstAnswer == "") says else firstAnswer,
    lateAnswer' = (lateAnswer or (over and says != "auto")),
    payouts' = if (says == "rejected") payouts else payouts + 1,
    paidOut' = if (says == "rejected") paidOut else paidOut + rest(FIRST_PRICE, saw),
  }

  action deadline = all { not(over), over' = true, sent' = sent, price' = price, samePerson' = samePerson, told' = told, keepClaim, keepRuns, keepRefund }
  // 榊が答えを送る。応答が無ければ、同じ答えを何度でも送り直す。期限の後に初めて送ることもある。
  action send(says: str): bool = all { sent' = sent.union(Set(says)), over' = over, price' = price, samePerson' = samePerson, told' = told, keepClaim, keepRuns, keepRefund }

  // 本部が、届いた答えを処理する。届いた答えは残り、もう一度届く。
  action receive(rules: Rules, says: str): bool = {
    val late = over and rules.refusesLate
    val decided = answer != "" and (rules.recordedFirst or not(late))
    all {
      sent.contains(says), answering == "",
      if (decided) all { told' = told.union(Set(answer)), answering' = "", answeringSaw' = IDLE, keepClaim }
      else if (late) all { told' = told.union(Set("overdue")), answering' = "", answeringSaw' = IDLE, keepClaim }
      else if (rules.locks) all { settle(says, refunded), told' = told.union(Set(says)), answering' = "", answeringSaw' = IDLE }
      else all { answering' = says, answeringSaw' = refunded, told' = told, keepClaim },
      closing' = closing, keepPost, keepRefund,
    }
  }
  // 期限の後に起動した処理が、答えの無い申し立てを確定する。起動が遅れることも、二つが重なることもある。
  action close(rules: Rules, r: int): bool = all {
    over, answer == "", closing.get(r) == IDLE,
    if (rules.locks and rules.paidTogether) all { settle("auto", refunded), closing' = closing }
    else all {
      closing' = closing.set(r, refunded), answer' = answer, firstAnswer' = firstAnswer, lateAnswer' = lateAnswer,
      payouts' = if (rules.paidTogether) payouts else payouts + 1,
      paidOut' = if (rules.paidTogether) paidOut else paidOut + rest(FIRST_PRICE, refunded),
    },
    answering' = answering, answeringSaw' = answeringSaw, told' = told, keepPost, keepRefund,
  }
  // 中止の返金の処理。知らせが二度届くか、途中で止まって起動し直すと、同じ券をもう一度見る。
  action refund(rules: Rules, r: int): bool = all {
    refunds == 0, refunding.get(r) == IDLE,
    val saw = if (rules.deductsPayout) paidOut else 0
    if (rules.locks) all { refunds' = refunds + 1, refunded' = refunded + rest(price, saw), refunding' = refunding }
    else all { refunds' = refunds, refunded' = refunded, refunding' = refunding.set(r, saw) },
    told' = told, keepClaim, keepRuns, keepPost,
  }

  // 読んだまま書く案と、払う記録を先に確定する案だけで起きる。
  action writeAnswer = all {
    answering != "", settle(answering, answeringSaw), told' = told.union(Set(answering)), answering' = "", answeringSaw' = IDLE, closing' = closing, keepPost, keepRefund,
  }
  action writeClose(rules: Rules, r: int): bool = all {
    closing.get(r) != IDLE, closing' = closing.set(r, IDLE),
    if (rules.paidTogether) settle("auto", closing.get(r))
    else all { answer' = "auto", firstAnswer' = if (firstAnswer == "") "auto" else firstAnswer, lateAnswer' = lateAnswer, payouts' = payouts, paidOut' = paidOut },
    answering' = answering, answeringSaw' = answeringSaw, told' = told, keepPost, keepRefund,
  }
  action writeRefund(r: int): bool = all {
    refunding.get(r) != IDLE, refunds' = refunds + 1, refunded' = refunded + rest(price, refunding.get(r)), refunding' = refunding.set(r, IDLE), told' = told, keepClaim, keepRuns, keepPost,
  }
  // 書く前に処理が止まる。
  action stop(r: int): bool = all {
    closing.get(r) != IDLE or refunding.get(r) != IDLE, closing' = closing.set(r, IDLE), refunding' = refunding.set(r, IDLE),
    answering' = answering, answeringSaw' = answeringSaw, refunds' = refunds, refunded' = refunded, told' = told, keepClaim, keepPost,
  }
  action stutter = all { told' = told, keepClaim, keepRuns, keepRefund, keepPost }

  action stepWith(rules: Rules): bool = {
    nondet r = RUNS.oneOf()
    nondet says = Set("upheld", "rejected").oneOf()
    any {
      deadline, send(says), receive(rules, says), close(rules, r), refund(rules, r),
      writeAnswer, writeClose(rules, r), writeRefund(r), stop(r), stutter,
    }
  }
  action step = stepWith(DESIGN)

  val answerStays = answer == firstAnswer
  val noLateAnswer = not(lateAnswer)
  // 榊の画面へ返した扱いは、後から変わらない。期限を過ぎたと返すのは、榊の答えが残っていないときだけである。
  val toldIsFinal = told.forall(t => t == answer or (t == "overdue" and answer.in(Set("", "auto"))))
  val paidOnce = and { payouts <= 1, answer.in(Set("upheld", "auto")) implies payouts == 1, answer == "rejected" implies payouts == 0 }
  val refundedOnce = refunds <= 1
  // 償いと返金の両方が決まった時の額。同じ人なら、順序によらず、合計が最初に売れた時の値段になる。別の人なら、それぞれの額を渡す。
  val sameTotal = (payouts > 0 and refunds > 0) implies
    if (samePerson) paidOut + refunded == FIRST_PRICE else paidOut == FIRST_PRICE and refunded == price

  // 前件に届く例
  // 期限の前に認めないと答え、応答が届かず、期限の後に送り直す。初めの答えが返り、確定の処理は何もしない。
  run resentAfterDeadlineTest =
    init.then(send("rejected")).then(receive(DESIGN, "rejected")).then(deadline).then(receive(DESIGN, "rejected"))
      .expect(answer == "rejected" and told == Set("rejected") and payouts == 0).then(close(DESIGN, 1)).fail()
  // 期限が来たが、確定の処理が遅れている。その間に届いた答えは受け付けず、後で動いた処理が、申し立てのとおりに確定する。
  run answerBeforeLateCloseTest =
    init.then(send("rejected")).then(deadline).then(receive(DESIGN, "rejected")).expect(answer == "" and told == Set("overdue"))
      .then(close(DESIGN, 1)).expect(answer == "auto" and payouts == 1)
  // 確定の処理が二度動いても、二度目は何もしない。
  run closedTwiceTest = init.then(deadline).then(close(DESIGN, 1)).expect(payouts == 1).then(close(DESIGN, 2)).fail()
  // 認める答えが二度届いても、払う記録は一件である。
  run upheldTwiceTest =
    init.then(send("upheld")).then(receive(DESIGN, "upheld")).then(receive(DESIGN, "upheld")).expect(answer == "upheld" and payouts == 1)
  // 償いが先でも、返金が先でも、同じ人が受け取る合計は同じである。
  run payoutThenRefundTest =
    initWith(1, true).then(deadline).then(close(DESIGN, 1)).then(refund(DESIGN, 1)).expect(paidOut == 2 and refunded == 0 and refunds == 1)
  run refundThenPayoutTest =
    initWith(1, true).then(refund(DESIGN, 1)).then(deadline).then(close(DESIGN, 1)).expect(refunded == 1 and paidOut == 1)
  // 無償で譲られた持ち主と、代金を払った人には、それぞれの額を渡す。
  run differentPeopleTest =
    initWith(2, false).then(deadline).then(close(DESIGN, 1)).then(refund(DESIGN, 1)).expect(paidOut == 2 and refunded == 2)
  // 中止の返金の処理が二度動いても、二度目は何もしない。
  run refundedTwiceTest = init.then(refund(DESIGN, 1)).expect(refunds == 1).then(refund(DESIGN, 2)).fail()
}
