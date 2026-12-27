// 取り消した後の返金と締めの手順から、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「取り消した後の返金と締め.qnt」と同じである。stepAsAgreed は今の手順のままで、ほかは条件を一つずつ外した形である。
module cancelThenRefund_before {
  type Plan = { rechecks: bool, countsPending: bool, sameKey: bool, cutsFirst: bool, paysStated: bool, waitsAnswer: bool, subtracts: bool }
  pure val CHOSEN: Plan = { rechecks: true, countsPending: true, sameKey: true, cutsFirst: true, paysStated: true, waitsAnswer: true, subtracts: true }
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
  var closedTo: int                        // 最後の支払明細に載せた答えの番号（検査のためだけに持つ）

  pure def feeOf(fs: Set[str]): int =
    if (not(fs.contains("cancel"))) PAID else (PAID - (if (fs.contains("decide")) CUT else 0)) / 2
  pure def computed(p: Plan, fs: Set[str]): int =
    if (p.cutsFirst or not(fs.contains("decide"))) feeOf(fs) else PAID / 2 - CUT
  def counted(p: Plan): int = refunds.foldl(0, (a, r) => if (r.done or p.countsPending) a + r.amount else a)
  val stated = statements.foldl(0, (a, s) => a + s.amount)

  action init = all { facts' = Set(), reading' = JOBS.mapBy(_ => IDLE), refunds' = [], sales' = [], statements' = [], closing' = 0, closedTo' = 0 }
  action read(p: Plan, j: (str, int)): bool = all {
    not(reading.get(j).on), not(facts.contains(j._1)), j._1 == "decide" implies facts.contains("cancel"),
    reading' = reading.set(j, { on: true, facts: facts, refunded: counted(p) }),
    facts' = facts, refunds' = refunds, sales' = sales, statements' = statements, closing' = closing, closedTo' = closedTo,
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
      statements' = statements, closing' = closing, closedTo' = closedTo,
    }
  }
  // カード会社に頼む。答えが来るまで、頼み直すことがある。同じ冪等キーなら、動くのは一度だけである。
  action send(p: Plan, i: int): bool = all {
    not(refunds[i].done), refunds[i].sent < 2,
    refunds' = refunds.replaceAt(i, { ...refunds[i], sent: refunds[i].sent + 1, moved: if (p.sameKey) 1 else refunds[i].moved + 1 }),
    facts' = facts, reading' = reading, sales' = sales, statements' = statements, closing' = closing, closedTo' = closedTo,
  }
  action hear(p: Plan, i: int): bool = all {
    p.waitsAnswer implies refunds[i].sent > 0, not(refunds[i].done), refunds' = refunds.replaceAt(i, { ...refunds[i], done: true }),
    facts' = facts, reading' = reading, sales' = sales, statements' = statements, closing' = closing, closedTo' = closedTo,
  }
  action closeRead = all {
    closing == 0, sales.length() > 0, statements.length() < 3, closing' = sales.length(), closedTo' = closedTo,
    facts' = facts, reading' = reading, refunds' = refunds, sales' = sales, statements' = statements,
  }
  // 読んだ番号までの答えと、前の支払明細までの合計との差を、一枚にする。
  action closeCommit(p: Plan): bool = all {
    closing > 0, statements' = statements.append({ amount: sales[closing - 1] - (if (p.subtracts) stated else 0), landed: 0, sent: false }), closing' = 0, closedTo' = closing,
    facts' = facts, reading' = reading, refunds' = refunds, sales' = sales,
  }
  // 受け付けられた振込。受け付けられない間は、この操作が起きず、その間に売上が変わることがある。
  action pay(p: Plan, i: int): bool = {
    val amount = if (p.paysStated or statements[i].amount <= 0) statements[i].amount else sales[sales.length() - 1]
    all {
      not(statements[i].sent),
      statements' = statements.replaceAt(i, { ...statements[i], sent: true, landed: if (amount > 0) amount else 0 }),
      facts' = facts, reading' = reading, refunds' = refunds, sales' = sales, closing' = closing, closedTo' = closedTo,
    }
  }
  action stutter = all { facts' = facts, reading' = reading, refunds' = refunds, sales' = sales, statements' = statements, closing' = closing, closedTo' = closedTo }
  action stepOf(p: Plan): bool = {
    nondet j = JOBS.oneOf()
    any {
      read(p, j), commit(p, j), closeRead, closeCommit(p), stutter,
      all { refunds.length() > 0, { nondet i = 0.to(refunds.length() - 1).oneOf() any { send(p, i), hear(p, i) } } },
      all { statements.length() > 0, { nondet i = 0.to(statements.length() - 1).oneOf() pay(p, i) } },
    }
  }
  action step = stepAsAgreed
  action stepAsAgreed = stepOf(CHOSEN)

  val refunded = refunds.foldl(0, (a, r) => a + r.amount * r.moved)
  val neverTooMuch = refunded <= PAID - feeOf(facts)
  // すべての返金の答えが届いていれば、返した額は、決まった事実による額とちょうど同じである。
  val exactWhenSettled = refunds.select(r => not(r.done)).length() == 0 implies refunded == PAID - feeOf(facts)
  // すべて振り込めば、口座に入った額と、後の月へ繰り越した額の合計は、支払明細に載せた額の合計になる。
  val landed = statements.foldl(0, (a, s) => a + s.landed)
  val carried = statements.foldl(0, (a, s) => if (s.amount < 0) a + s.amount else a)
  val hostExact = statements.select(s => not(s.sent)).length() == 0 implies landed + carried == stated
  val statedOnce = closedTo > 0 implies stated == sales[closedTo - 1]

  // 読んだ時の額のまま確定する。
  action stepNoRecheck = stepOf({ ...CHOSEN, rechecks: false })
  // 答えの無い返金を、返していないと数える。
  action stepIgnorePending = stepOf({ ...CHOSEN, countsPending: false })
  // 答えの無い返金を、返し終えたと残す。
  action stepAssumeDone = stepOf({ ...CHOSEN, waitsAnswer: false })
  // 頼み直すたびに、新しい冪等キーを付ける。
  action stepNewKey = stepOf({ ...CHOSEN, sameKey: false })
  // 率を掛けた後の額から、使えなかった分をそのまま引く。
  action stepCutAfterRate = stepOf({ ...CHOSEN, cutsFirst: false })
  // 振込を頼み直すとき、支払明細の額ではなく、いまの売上を払う。
  action stepPayCurrent = stepOf({ ...CHOSEN, paysStated: false })
  // 前の支払明細に載せた額を引かず、いまの売上の全部を載せる。
  action stepStateWhole = stepOf({ ...CHOSEN, subtracts: false })
}
