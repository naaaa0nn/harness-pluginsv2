// 締めと、取消しや使えなかった結果の受付が前後しても、売上が一つの明細にだけ入り、訂正が引ききられるかを調べる。
// 一つの明細を、二人が重ねて支払ったと記録しようとする場合も調べる。
// 検証する資料：貸す人への支払いの永続化の「保存の保証」「操作が重なったとき」、業務知識の「何を締めるか」「支払う額を計算する」。
// 予約1、2、3は、1月目、2月目、3月目に終わる。額は手数料を引いた後の額で、6、4、4とする。取消料は半分である。
module payout_closing {
  type Line = { sale: int, statement: int, month: int, net: int }
  pure val SALES = Set(1, 2, 3)
  pure val LAST = 5
  pure def full(r: int): int = if (r == 1) 6 else 4
  pure def least(a: int, b: int): int = if (a < b) a else b

  var now: int                  // 今の月。月が替わる一歩が、翌月1日0時である
  var closed: int               // 締め終えた最後の月
  var cancelled: int -> int     // 取り消した月。0 は取消しなし
  var unusable: int -> int      // 使えなかった結果を受け付けた月。0 は受付なし
  var reading: int -> int       // 二つの締めの作業が、これから締めると読んだ月。0 は作業なし
  var lines: Set[Line]          // 明細に載せた売上
  var statements: int           // 作った明細の数
  var deducted: int             // これまでに引いた訂正額の合計
  var paid: int                 // 最後の明細の支払額
  var payState: int -> str      // 最初の明細の支払いを記録する二人。new、ok（まだ支払っていないと読んだ）、done
  var paidTimes: int            // 最初の明細を支払ったと記録した回数

  action init = all {
    now' = 1, closed' = 0, cancelled' = SALES.mapBy(_ => 0), unusable' = SALES.mapBy(_ => 0),
    reading' = Set(1, 2).mapBy(_ => 0), lines' = Set(), statements' = 0, deducted' = 0, paid' = 0,
    payState' = Set(1, 2).mapBy(_ => "new"), paidTimes' = 0,
  }
  action keepPay = all { payState' = payState, paidTimes' = paidTimes }
  action keepBook = all { closed' = closed, lines' = lines, statements' = statements, deducted' = deducted, paid' = paid }
  action keepFacts = all { now' = now, cancelled' = cancelled, unusable' = unusable }

  def monthOf(r: int): int = if (cancelled.get(r) > 0) cancelled.get(r) else r
  // m 月分の締めで載せる額。翌月1日0時より前に受け付けた結果だけを使う。
  def netAt(r: int, m: int): int = if (cancelled.get(r) > 0) full(r) / 2
    else if (unusable.get(r) > 0 and unusable.get(r) <= m) 0 else full(r)
  // 締めた後に使えなかったと決まり、m 月分までに引くべき額の合計。
  def owed(m: int): int = SALES.fold(0, (sum, r) =>
    if (unusable.get(r) > r and unusable.get(r) <= m) sum + full(r) else sum)

  action nextMonth = all { // 前の月を締めてから、次の月へ進む
    now < LAST, closed == now - 1, now' = now + 1,
    cancelled' = cancelled, unusable' = unusable, reading' = reading, keepBook, keepPay,
  }
  action cancel(r: int): bool = all {
    r > 1, now <= r, monthOf(r) == r, cancelled.get(r) == 0, unusable.get(r) == 0,
    cancelled' = cancelled.set(r, now), unusable' = unusable, now' = now, reading' = reading, keepBook, keepPay,
  }
  action acceptUnusable(r: int): bool = all {
    now >= r, cancelled.get(r) == 0, unusable.get(r) == 0,
    unusable' = unusable.set(r, now), cancelled' = cancelled, now' = now, reading' = reading, keepBook, keepPay,
  }
  action startClose(w: int): bool = all {
    reading.get(w) == 0, now > closed + 1, reading' = reading.set(w, closed + 1), keepFacts, keepBook, keepPay,
  }
  // 明細を確定する。targets は載せる予約、net は載せる額、rest は引き残している訂正額である。
  action commitClose(w: int, targets: Set[int], net: int -> int, rest: int): bool = all {
    reading.get(w) > 0, reading' = reading.set(w, 0), keepFacts, keepPay,
    val sales = targets.fold(0, (sum, r) => sum + net.get(r))
    all {
      lines' = lines.union(targets.map(r => { sale: r, statement: statements + 1, month: reading.get(w), net: net.get(r) })),
      deducted' = deducted + least(sales, rest), paid' = sales - least(sales, rest),
      statements' = statements + 1, closed' = reading.get(w),
    },
  }
  action dropClose(w: int): bool = all { // すでに締めた月なら、明細を作らずに終える
    reading.get(w) > 0, reading.get(w) <= closed, reading' = reading.set(w, 0), keepFacts, keepBook, keepPay,
  }
  // 最初の明細に支払う額があるか。
  val firstPayable = lines.filter(l => l.statement == 1).exists(l => l.net > 0)
  action readPay(w: int): bool = all {
    firstPayable, paidTimes == 0, payState.get(w) == "new", payState' = payState.set(w, "ok"), paidTimes' = paidTimes,
    keepFacts, keepBook, reading' = reading,
  }
  action commitPay(w: int, accept: bool): bool = all {
    payState.get(w) == "ok", payState' = payState.set(w, "done"), paidTimes' = if (accept) paidTimes + 1 else paidTimes,
    keepFacts, keepBook, reading' = reading,
  }
  action stutter = all { keepFacts, keepBook, keepPay, reading' = reading }

  def targetsOf(m: int): Set[int] = SALES.filter(r => monthOf(r) == m)
  def netsOf(m: int): int -> int = SALES.mapBy(r => netAt(r, m))
  action closeByRule(w: int): bool = all { reading.get(w) == closed + 1,
    commitClose(w, targetsOf(reading.get(w)), netsOf(reading.get(w)), owed(reading.get(w)) - deducted) }
  action events(r: int, w: int): bool = any {
    nextMonth, cancel(r), acceptUnusable(r), startClose(w), dropClose(w), readPay(w), stutter }
  action step = {
    nondet r = SALES.oneOf()
    nondet w = Set(1, 2).oneOf()
    any { events(r, w), closeByRule(w), commitPay(w, paidTimes == 0) }
  }

  // 一つの売上は、一つの明細にだけ入る。
  val saleOnce = lines.forall(a => lines.forall(b => a.sale == b.sale implies a.statement == b.statement))
  // 明細の額は、その月の締めの時刻より前に受け付けた取消しと結果だけで決まる。
  val netByReceipt = lines.forall(l => l.net == netAt(l.sale, l.month))
  // 引くべき額より多く引かない。
  val neverOverDeducted = deducted <= owed(closed)
  // 引き残しがある間は、支払わない。
  val noPayWhileOwed = paid > 0 implies deducted == owed(closed)

  // 一つの明細を支払ったと記録するのは、一度だけである。
  val paidOnce = paidTimes <= 1

  action closeMonth = nextMonth.then(startClose(1)).then(closeByRule(1))
  run carryOverTest = init.then(nextMonth).then(acceptUnusable(1)).then(startClose(1)).then(closeByRule(1)).expect(paid == 6)
    .then(closeMonth).expect(paid == 0 and deducted == 4).then(closeMonth).expect(paid == 2 and deducted == 6)
  run receiptBeforeCloseTest = init.then(acceptUnusable(1)).then(closeMonth).expect(paid == 0 and owed(1) == 0)
  run cancelMonthTest = init.then(cancel(2)).then(closeMonth).expect(paid == 8).then(closeMonth).expect(paid == 0)
  run twoClosersTest = init.then(nextMonth).then(startClose(1)).then(startClose(2)).then(closeByRule(1))
    .then(dropClose(2)).expect(statements == 1)
  run payOnceTest = init.then(closeMonth).then(readPay(1)).then(readPay(2)).then(commitPay(1, paidTimes == 0))
    .then(commitPay(2, paidTimes == 0)).expect(paidTimes == 1)
}
