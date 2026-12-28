// 月次締めと、取消しや利用不能の受付が前後しても、売上が一つの支払明細にだけ計上され、控除すべき額が過不足なく控除されるかを調べる。
// 一つの支払明細の支払時刻を、二人の運営担当者が重ねて記録しようとする場合も調べる。
// 検証する資料：貸主への支払いの抽象モデル。注釈の I、A、O、P は、その資料の記号である。
// 貸主一人を扱う。予約1、2、3の利用終了時刻は、1月目、2月目、3月目にある。予約2の利用開始時刻だけは、1月目にある。
// 売上は手数料を引いた後の額で、6、4、4とする。取消料は半分である。
module payout_closing {
  type Line = { sale: int, book: int, month: int, net: int }     // 支払明細に計上した売上
  type Book = { month: int, sales: int, deduct: int }            // 支払明細。売上の合計と、控除額の合計
  type State = {
    now: int,                    // 今の月。月が替わる一歩が、翌月1日0時である
    cancelled: int -> int,       // 取消時刻の月。0 は取消しなし
    unusable: int -> int,        // 利用不能の受付時刻の月。0 は受付なし
    reading: int -> int,         // 二つの月次締めの作業が、これから対象月にすると読んだ月。0 は作業なし
    closed: int,                 // 月次締めを終えた最後の対象月
    lines: Set[Line], books: List[Book],
    pay: int -> str,             // 最初の支払明細の支払時刻を記録する、二人の運営担当者。new、ok（未払いだと確かめた）、done
    paidAt: int,                 // 最初の支払明細の、支払時刻の月。0 は記録なし
    // ここから下は検査用である。
    paidTimes: int, byOther: bool, refusedWrongly: bool, acceptedWrongly: bool,
    repeatWrongly: bool,         // 「もう記録されている」と答えるべき時に答えないか、違う時に答えたか
  }
  pure val SALES = Set(1, 2, 3)
  pure val LAST = 5
  pure val WORKERS = Set(1, 2)
  pure def full(r: int): int = if (r == 1) 6 else 4
  pure def startOf(r: int): int = if (r == 2) 1 else r
  pure def least(a: int, b: int): int = if (a < b) a else b
  var s: State

  // 導く値
  def monthOf(r: int): int = if (s.cancelled.get(r) > 0) s.cancelled.get(r) else r
  // m 月を対象月とする月次締めで計上する額。月次締めの時刻より前に受け付けた利用不能の合意だけを反映する。
  def netAt(r: int, m: int): int = if (s.cancelled.get(r) > 0) full(r) / 2
    else if (s.unusable.get(r) > 0 and s.unusable.get(r) <= m) 0 else full(r)
  // 月次締めの後に受け付けた利用不能の合意のために、m 月分までに控除すべき額の合計。
  def owed(m: int): int = SALES.fold(0, (sum, r) =>
    if (s.unusable.get(r) > r and s.unusable.get(r) <= m) sum + full(r) else sum)
  // 初めから i 番目までの支払明細の、控除額の合計。
  def deductedTo(i: int): int = 0.to(i - 1).fold(0, (sum, j) => if (j < s.books.length()) sum + s.books[j].deduct else sum)
  def deducted: int = deductedTo(s.books.length())
  pure def payable(b: Book): int = b.sales - b.deduct
  def firstPayable: bool = s.books.length() > 0 and payable(s.books[0]) > 0

  action init = s' = {
    now: 1, cancelled: SALES.mapBy(_ => 0), unusable: SALES.mapBy(_ => 0), reading: WORKERS.mapBy(_ => 0),
    closed: 0, lines: Set(), books: [], pay: WORKERS.mapBy(_ => "new"), paidAt: 0,
    paidTimes: 0, byOther: false, refusedWrongly: false, acceptedWrongly: false, repeatWrongly: false,
  }
  // 月次締めが遅れて、次の月に進んでいてもよい。
  action nextMonth = all { s.now < LAST, s' = s.with("now", s.now + 1) }
  action stutter = s' = s

  // O3 ほかの業務で、予約の終わり方が決まる。
  action cancel(r: int): bool = all {
    r > 1, s.now <= startOf(r), s.cancelled.get(r) == 0, s.unusable.get(r) == 0,
    s' = s.with("cancelled", s.cancelled.set(r, s.now)),
  }
  action acceptUnusable(r: int): bool = all {
    s.now >= startOf(r), s.cancelled.get(r) == 0, s.unusable.get(r) == 0,
    s' = s.with("unusable", s.unusable.set(r, s.now)),
  }

  // O1 月次締めを行う。後の対象月の月次締めは、前の対象月の月次締めを終えてから行う（P4）。
  action startClose(w: int, from: int): bool = all {
    s.reading.get(w) == 0, s.now >= from, s' = s.with("reading", s.reading.set(w, s.closed + 1)),
  }
  // 支払明細、計上する売上、控除を、一度に残す（P1、P3）。net は計上する額、rest は未控除額である。
  action commitClose(w: int, targets: Set[int], net: int -> int, rest: int): bool = all {
    s.reading.get(w) > 0,
    val sales = targets.fold(0, (sum, r) => sum + net.get(r))
    val book = { month: s.reading.get(w), sales: sales, deduct: least(sales, rest) }
    s' = s.with("reading", s.reading.set(w, 0)).with("closed", s.reading.get(w)).with("books", s.books.append(book))
      .with("lines", s.lines.union(targets.map(r => { sale: r, book: s.books.length() + 1, month: book.month, net: net.get(r) }))),
  }
  // A3 月次締めを終えた対象月なら、何も残さずに終える。
  action dropClose(w: int): bool = all {
    s.reading.get(w) > 0, s.reading.get(w) <= s.closed, s' = s.with("reading", s.reading.set(w, 0)),
  }
  def targetsOf(m: int): Set[int] = SALES.filter(r => monthOf(r) == m)
  def netsOf(m: int): int -> int = SALES.mapBy(r => netAt(r, m))
  def restOf(m: int): int = owed(m) - deducted

  // O2 支払時刻を記録する。at は、運営担当者が伝えた支払時刻の月である。
  // 答えの ALREADY は「もう記録されている」で、何も変えない（A4）。
  pure val YES = "yes"
  pure val NO = "no"
  pure val ALREADY = "already"
  pure def judged(t: State, ok: bool, same: bool, answer: str): State =
    t.with("refusedWrongly", t.refusedWrongly or (ok and answer != YES))
     .with("acceptedWrongly", t.acceptedWrongly or (answer == YES and not(ok)))
     .with("repeatWrongly", t.repeatWrongly or (same != (answer == ALREADY)))
  // A4 同じ支払時刻が、もう記録されているか。
  def paySame(at: int): bool = s.paidTimes > 0 and s.paidAt == at
  def payOk: bool = firstPayable and s.paidTimes == 0
  // O2 ④⑤ 1月目の月次締めの時刻は、2月目の初めである。月次締めが遅れても変わらない。
  def afterClosing(at: int): bool = s.books.length() > 0 and at > s.books[0].month
  def inTime(at: int): bool = afterClosing(at) and at <= s.now
  action readPay(w: int): bool = all { payOk, s.pay.get(w) == "new", s' = s.with("pay", s.pay.set(w, "ok")) }
  action commitPay(w: int, at: int, answer: str): bool = all { s.pay.get(w) == "ok",
    val t = judged(s, payOk and inTime(at), paySame(at), answer).with("pay", s.pay.set(w, "done"))
    s' = if (answer == YES) t.with("paidAt", at).with("paidTimes", s.paidTimes + 1) else t }
  // 運営担当者でない人が記録しようとする。
  action otherPay(at: int, answer: str): bool = all { s.paidTimes < 2,
    val t = judged(s, false, false, answer)
    s' = if (answer == YES) t.with("paidAt", at).with("paidTimes", s.paidTimes + 1).with("byOther", true) else t }

  // 今の決まり
  action closeNow(w: int): bool = all { s.reading.get(w) == s.closed + 1,
    commitClose(w, targetsOf(s.reading.get(w)), netsOf(s.reading.get(w)), restOf(s.reading.get(w))) }
  pure def answerOf(same: bool, ok: bool): str = if (same) ALREADY else if (ok) YES else NO
  action payBy(w: int, at: int): bool = commitPay(w, at, answerOf(paySame(at), payOk and inTime(at)))
  action payNow(w: int, at: int): bool = any { payBy(w, at), otherPay(at, NO) }
  action events(r: int, w: int): bool = any { nextMonth, cancel(r), acceptUnusable(r), dropClose(w), readPay(w), stutter }
  action step = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), startClose(w, s.closed + 2), closeNow(w), payNow(w, at) }
  }

  // I1 月次締めを終えた対象月に決まった売上は、ちょうど一つの支払明細に計上される。月次締めを終えていない月の売上は、計上されていない。
  val saleOnOneBook = SALES.forall(r =>
    s.lines.filter(l => l.sale == r).size() == (if (monthOf(r) <= s.closed) 1 else 0))
  // I2 月次締めを終えた対象月には、売上も控除も無くても、支払明細がちょうど一つある。
  val oneBookPerMonth = s.books.length() == s.closed and
    s.books.indices().forall(i => s.books[i].month == i + 1)
  // I3 計上済みの売上の額は、対象月の月次締めの時刻より前に決まったことだけで決まる。後で何が起きても変わらない。
  val saleFixedAtClose = s.lines.forall(l => l.net == netAt(l.sale, l.month))
  // I4 控除額の合計は、控除すべき額の合計を超えない。
  val neverOverDeducted = s.books.indices().forall(i => deductedTo(i + 1) <= owed(s.books[i].month))
  // I5 支払額が0円より大きい支払明細では、未控除額が残らない。
  val noPayWhileOwed = s.books.indices().forall(i =>
    payable(s.books[i]) > 0 implies deductedTo(i + 1) == owed(s.books[i].month))
  // I6 支払時刻の記録は、一つの支払明細に多くても一つである。
  val paidOnce = s.paidTimes <= 1
  // I7 支払時刻の記録がある支払明細は、支払額が0円より大きい。
  val paidHasAmount = s.paidTimes > 0 implies firstPayable
  // I8 支払時刻は、今より後にならない。
  val notFuture = s.paidAt <= s.now
  // I9 支払時刻を記録したのは、運営担当者である。
  val onlyOperator = not(s.byOther)
  // I10 支払時刻は、対象月の月次締めの時刻より前にならない。
  val notBeforeClosing = s.paidTimes > 0 implies afterClosing(s.paidAt)
  // A1 事前条件がそろえば断らない。
  val noWrongRefusal = not(s.refusedWrongly)
  // A2 事前条件が欠ければ受けない。
  val noWrongAccept = not(s.acceptedWrongly)

  // A4 同じ支払時刻がもう記録されている時に、そしてその時だけ、もう記録されていると答える。
  val noWrongRepeat = not(s.repeatWrongly)

  action closeMonth = nextMonth.then(startClose(1, s.closed + 2)).then(closeNow(1))
  def lastPayable: int = payable(s.books[s.books.length() - 1])
  run carryOverTest = init.then(nextMonth).then(acceptUnusable(1)).then(startClose(1, 2)).then(closeNow(1)).expect(lastPayable == 6)
    .then(closeMonth).expect(lastPayable == 0 and deducted == 4).then(closeMonth).expect(lastPayable == 2 and deducted == 6)
  run cancelMonthTest = init.then(cancel(3)).then(closeMonth).expect(lastPayable == 8)
    .then(closeMonth).then(closeMonth).expect(s.books[2].sales == 0)
  run emptyMonthTest = init.then(4.reps(_ => closeMonth)).expect(s.books.length() == 4 and s.books[3] == { month: 4, sales: 0, deduct: 0 })
  run receiptBeforeCloseTest = init.then(acceptUnusable(1)).then(closeMonth).expect(lastPayable == 0 and owed(1) == 0)
  // 利用終了時刻の月より前の月に利用不能の合意を受け付けると、未控除額は生まれず、売上が0円で計上される。
  run receiptBeforeEndTest = init.then(acceptUnusable(2)).then(closeMonth).then(closeMonth).expect(s.books[1].sales == 0 and owed(2) == 0)
  // 月次締めが二か月遅れても、利用不能の合意を受け付けた月の順に扱う。
  run lateCloseTest = init.then(2.reps(_ => nextMonth)).then(acceptUnusable(1)).then(startClose(1, 2)).then(closeNow(1))
    .then(startClose(1, 3)).then(closeNow(1)).expect(s.books[0].sales == 6 and s.books[1].deduct == 0)
    .then(closeMonth).expect(s.books[2].deduct == 4)
  run twoClosersTest = init.then(nextMonth).then(startClose(1, 2)).then(startClose(2, 2)).then(closeNow(1))
    .then(dropClose(2)).expect(s.books.length() == 1)
  run twoRecordsTest = init.then(closeMonth).then(readPay(1)).then(readPay(2)).then(payBy(1, 2))
    .then(payBy(2, 2)).expect(s.paidTimes == 1)
  // 2月目を支払時刻とする記録の後、3月目に、同じ支払時刻の記録か、別の支払時刻の記録が届く。
  run samePayTest = init.then(closeMonth).then(readPay(1)).then(readPay(2)).then(payBy(1, 2)).then(nextMonth)
    .then(payBy(2, 2)).expect(s.paidTimes == 1 and s.paidAt == 2 and noWrongRepeat)
  run otherTimePayTest = init.then(closeMonth).then(readPay(1)).then(readPay(2)).then(payBy(1, 2)).then(nextMonth)
    .then(payBy(2, 3)).expect(s.paidTimes == 1 and s.paidAt == 2 and noWrongRepeat)
  run zeroAmountTest = init.then(acceptUnusable(1)).then(closeMonth).then(readPay(1)).fail()
  run futureRecordTest = init.then(closeMonth).then(readPay(1)).then(payBy(1, 3)).expect(s.paidTimes == 0)
  // 月次締めの時刻より前の時刻を支払時刻とする記録を断り、月次締めの時刻から後の月の記録は受ける。
  run beforeClosingTest = init.then(closeMonth).then(readPay(1)).then(readPay(2))
    .then(payBy(1, 1)).expect(s.paidTimes == 0)
    .then(payBy(2, 2)).expect(s.paidAt == 2)
}
