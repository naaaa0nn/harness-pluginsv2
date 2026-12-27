// 取り消した後に、使えなかった時間を運営の人が決め、取消料を求め直すとき、返金の頼み直し、締め、振込の頼み直しが重なっても、返す額と貸す人に払う額が正しいか。
// 使えなかったかどうかと、その長さは、人が決める。モデルは、決めた結果を受け取った後だけを調べる。
// 性質と、もとになる業務の決まり：
//   neverTooMuch       RULE-15、RULE-19「同じ差を二度動かさない」
//   exactWhenSettled   RULE-15、RULE-19「受け取った額と、負うべき額の差は、必ず返金か請求になる」
//   hostExact          RULE-23「払い終えた支払明細は変えない」、RULE-24「どの予約の売上も、決まった分だけを一度だけ払う」
//
// 場面：代金10を払った予約を、率50%の時刻に取り消す。後で運営が、4の分は使えなかったと決める。取消料と売上は、取り消した時に5、決めた後に(10-4)の50%の3になる。
// 失敗：同じ取り消しと、同じ決定が、二度届いて重なる。返金を頼んだ後に答えが失われ、頼み直す。締めが額を読んでから確定するまでに、売上が変わる。振込が受け付けられず、頼み直す。
// 捨てたもの：サービス料、端数、カードに返せない場合、操作できない間、締める日の時刻、振込の結果が分からない間のこと。
//
//   quint verify "取り消した後の返金と締め.qnt" --backend=tlc --step=step --invariants neverTooMuch exactWhenSettled hostExact → 違反なし
//   quint verify "取り消した後の返金と締め.qnt" --backend=tlc --step=stepNoRecheck --invariants neverTooMuch
//     → 違反。読んだ時の額のまま確定する。
//   quint verify "取り消した後の返金と締め.qnt" --backend=tlc --step=stepIgnorePending --invariants neverTooMuch
//     → 違反。答えの無い返金を、返していないと数える。
//   quint verify "取り消した後の返金と締め.qnt" --backend=tlc --step=stepNewKey --invariants neverTooMuch
//     → 違反。頼み直すたびに、新しい冪等キーを付ける。
//   quint verify "取り消した後の返金と締め.qnt" --backend=tlc --step=stepCutAfterRate --invariants neverTooMuch
//     → 違反。率を掛けた後の額から、使えなかった分をそのまま引く。
//   quint verify "取り消した後の返金と締め.qnt" --backend=tlc --step=stepPayCurrent --invariants hostExact
//     → 違反。振込を頼み直すとき、支払明細の額ではなく、いまの売上を払う。
//   quint test "取り消した後の返金と締め.qnt" → 取り消した後に返し、次の締めで売上を直す例
module cancelThenRefund {
  type Plan = { rechecks: bool, countsPending: bool, sameKey: bool, cutsFirst: bool, paysStated: bool }
  pure val CHOSEN: Plan = { rechecks: true, countsPending: true, sameKey: true, cutsFirst: true, paysStated: true }
  pure val PAID = 10
  pure val CUT = 4        // 運営が決めた、使えなかった分の代金
  type Refund = { amount: int, sent: int, moved: int, done: bool }   // moved は、カード会社の側で実際に動いた回数
  type Statement = { amount: int, landed: int, sent: bool }          // landed は、口座に入った額。負の額は振り込まず、後の月へ繰り越す
  pure val JOBS: Set[(str, int)] = Set(("cancel", 1), ("cancel", 2), ("decide", 1), ("decide", 2))
  type Reading = { on: bool, facts: Set[str], refunded: int }
  pure val IDLE: Reading = { on: false, facts: Set(), refunded: 0 }

  var facts: Set[str]                      // 確定した事実。取り消しと、運営の決定
  var reading: (str, int) -> Reading       // 同じ求めを運ぶ二つの処理が読んだ値
  var refunds: List[Refund]
  var sales: List[int]                     // 売上の答え。番号の順に足し、書き換えない
  var statements: List[Statement]
  var closing: int                         // 締めが読んだ、最後の答えの番号。0 は、締めていない

  pure def feeOf(fs: Set[str]): int =
    if (not(fs.contains("cancel"))) PAID else (PAID - (if (fs.contains("decide")) CUT else 0)) / 2
  pure def computed(p: Plan, fs: Set[str]): int =
    if (p.cutsFirst or not(fs.contains("decide"))) feeOf(fs) else PAID / 2 - CUT
  def counted(p: Plan): int = refunds.foldl(0, (a, r) => if (r.done or p.countsPending) a + r.amount else a)
  val stated = statements.foldl(0, (a, s) => a + s.amount)

  action init = all { facts' = Set(), reading' = JOBS.mapBy(_ => IDLE), refunds' = [], sales' = [], statements' = [], closing' = 0 }
  action read(p: Plan, j: (str, int)): bool = all {
    not(reading.get(j).on), not(facts.contains(j._1)), j._1 == "decide" implies facts.contains("cancel"),
    reading' = reading.set(j, { on: true, facts: facts, refunded: counted(p) }),
    facts' = facts, refunds' = refunds, sales' = sales, statements' = statements, closing' = closing,
  }
  // 事実、負担額、返す差、売上の答えを、一緒に確定する。すでに同じ事実があれば、何も足さない。
  action commit(p: Plan, j: (str, int)): bool = {
    val known = if (p.rechecks) facts else reading.get(j).facts
    val fs = known.union(Set(j._1))
    val due = PAID - (if (p.rechecks) counted(p) else reading.get(j).refunded) - computed(p, fs)
    val again = known.contains(j._1)
    all {
      reading.get(j).on, reading' = reading.set(j, IDLE), facts' = facts.union(Set(j._1)),
      refunds' = if (again or due <= 0) refunds else refunds.append({ amount: due, sent: 0, moved: 0, done: false }),
      sales' = if (again) sales else sales.append(computed(p, fs)),
      statements' = statements, closing' = closing,
    }
  }
  // カード会社に頼む。答えが来るまで、頼み直すことがある。同じ冪等キーなら、動くのは一度だけである。
  action send(p: Plan, i: int): bool = all {
    not(refunds[i].done), refunds[i].sent < 2,
    refunds' = refunds.replaceAt(i, { ...refunds[i], sent: refunds[i].sent + 1, moved: if (p.sameKey) 1 else refunds[i].moved + 1 }),
    facts' = facts, reading' = reading, sales' = sales, statements' = statements, closing' = closing,
  }
  action hear(i: int): bool = all {
    refunds[i].sent > 0, not(refunds[i].done), refunds' = refunds.replaceAt(i, { ...refunds[i], done: true }),
    facts' = facts, reading' = reading, sales' = sales, statements' = statements, closing' = closing,
  }
  action closeRead = all {
    closing == 0, sales.length() > 0, statements.length() < 3, closing' = sales.length(),
    facts' = facts, reading' = reading, refunds' = refunds, sales' = sales, statements' = statements,
  }
  // 読んだ番号までの答えと、前の支払明細までの合計との差を、一枚にする。
  action closeCommit = all {
    closing > 0, statements' = statements.append({ amount: sales[closing - 1] - stated, landed: 0, sent: false }), closing' = 0,
    facts' = facts, reading' = reading, refunds' = refunds, sales' = sales,
  }
  // 受け付けられた振込。受け付けられない間は、この操作が起きず、その間に売上が変わることがある。
  action pay(p: Plan, i: int): bool = {
    val amount = if (p.paysStated or statements[i].amount <= 0) statements[i].amount else sales[sales.length() - 1]
    all {
      not(statements[i].sent),
      statements' = statements.replaceAt(i, { ...statements[i], sent: true, landed: if (amount > 0) amount else 0 }),
      facts' = facts, reading' = reading, refunds' = refunds, sales' = sales, closing' = closing,
    }
  }
  action stutter = all { facts' = facts, reading' = reading, refunds' = refunds, sales' = sales, statements' = statements, closing' = closing }
  action stepOf(p: Plan): bool = {
    nondet j = JOBS.oneOf()
    any {
      read(p, j), commit(p, j), closeRead, closeCommit, stutter,
      all { refunds.length() > 0, { nondet i = 0.to(refunds.length() - 1).oneOf() any { send(p, i), hear(i) } } },
      all { statements.length() > 0, { nondet i = 0.to(statements.length() - 1).oneOf() pay(p, i) } },
    }
  }
  action step = stepOf(CHOSEN)
  action stepNoRecheck = stepOf({ ...CHOSEN, rechecks: false })
  action stepIgnorePending = stepOf({ ...CHOSEN, countsPending: false })
  action stepNewKey = stepOf({ ...CHOSEN, sameKey: false })
  action stepCutAfterRate = stepOf({ ...CHOSEN, cutsFirst: false })
  action stepPayCurrent = stepOf({ ...CHOSEN, paysStated: false })

  val refunded = refunds.foldl(0, (a, r) => a + r.amount * r.moved)
  val neverTooMuch = refunded <= PAID - feeOf(facts)
  // すべての返金の答えが届いていれば、返した額は、決まった事実による額とちょうど同じである。
  val exactWhenSettled = refunds.select(r => not(r.done)).length() == 0 implies refunded == PAID - feeOf(facts)
  // すべて振り込めば、口座に入った額と、後の月へ繰り越した額の合計は、支払明細に載せた額の合計になる。
  val landed = statements.foldl(0, (a, s) => a + s.landed)
  val carried = statements.foldl(0, (a, s) => if (s.amount < 0) a + s.amount else a)
  val hostExact = statements.select(s => not(s.sent)).length() == 0 implies landed + carried == stated

  // 返金の答えが来ないうちに締めて払い、後から、使えなかったと決まる。
  run cancelPaidThenDecidedTest =
    init.then(read(CHOSEN, ("cancel", 1))).then(commit(CHOSEN, ("cancel", 1))).then(send(CHOSEN, 0))
      .then(closeRead).then(closeCommit).then(pay(CHOSEN, 0))
      .then(read(CHOSEN, ("decide", 1))).then(commit(CHOSEN, ("decide", 1))).then(send(CHOSEN, 0)).then(send(CHOSEN, 1)).then(hear(0)).then(hear(1))
      .then(closeRead).then(closeCommit).then(pay(CHOSEN, 1))
      .expect(refunded == 7 and stated == 3 and landed == 5 and exactWhenSettled and hostExact)
  // 同じ決定が二度届き、どちらも確定の前に読む。
  run sameDecisionTwiceTest =
    init.then(read(CHOSEN, ("cancel", 1))).then(commit(CHOSEN, ("cancel", 1))).then(read(CHOSEN, ("decide", 1))).then(read(CHOSEN, ("decide", 2)))
      .then(commit(CHOSEN, ("decide", 1))).then(commit(CHOSEN, ("decide", 2))).expect(refunds.length() == 2 and sales == [5, 3])
  // 締めが売上を読んだ後、確定する前に、売上が変わる。変わった分は、次の締めに入る。
  run changedWhileClosingTest =
    init.then(read(CHOSEN, ("cancel", 1))).then(commit(CHOSEN, ("cancel", 1))).then(closeRead).then(read(CHOSEN, ("decide", 1))).then(commit(CHOSEN, ("decide", 1)))
      .then(closeCommit).expect(stated == 5).then(closeRead).then(closeCommit).expect(stated == 3)
}
