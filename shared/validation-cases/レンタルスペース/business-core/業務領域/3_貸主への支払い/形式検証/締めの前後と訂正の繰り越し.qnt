// 月次締めと、取消しや利用不能の受付が前後しても、売上が一つの支払明細にだけ計上され、控除すべき額が過不足なく控除されるかを調べる。
// 一つの支払明細の支払時刻を、二人の運営担当者が重ねて記録しようとする場合と、売上の訂正を貸主に知らせることも調べる。
// 検証する資料：貸主への支払いの業務知識、貸主への支払いの永続化、予約の業務知識、予約の永続化、利用不能の予約の業務連携。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 貸主一人を扱う。予約1、2、3の利用終了時刻は、1月目、2月目、3月目にある。予約2の利用開始時刻だけは、1月目にある。
// 売上は手数料を引いた後の額で、6、4、8とする。予約1の6は、2月分の4では控除しきれず、3月分の8では控除しきれる。取消料は半分である。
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
    pay: int -> str,             // 最初の支払明細の支払時刻を記録する、二人の運営担当者。new、unpaid（未払いだと確かめた）、other（未払いでないと確かめた）、done
    paidAt: int,                 // 最初の支払明細の支払時刻。0 は記録なし
    told: int -> int,            // 予約ごとの、売上の訂正を貸主に知らせた回数
    // ここから下は検査用である。
    paidTimes: int, byOther: bool, refusedWrongly: bool, acceptedWrongly: bool,
    repeatWrongly: bool,         // 「もう記録されている」と答えるべき時に答えないか、違う時に答えたか
  }
  pure val SALES = Set(1, 2, 3)
  pure val LAST = 5
  pure val WORKERS = Set(1, 2)
  pure def full(r: int): int = if (r == 1) 6 else if (r == 2) 4 else 8
  pure def startOf(r: int): int = if (r == 2) 1 else r
  pure def least(a: int, b: int): int = if (a < b) a else b
  // 運営担当者が伝える支払時刻。一つの月に、異なる時刻を二つ置く。二つが同じ時刻かどうかで、答えが変わるからである。
  pure def timeIn(month: int, which: int): int = 2 * month + which
  pure def monthIn(at: int): int = at / 2
  var s: State

  // ---- 状態から求める値 ----
  // 貸主への支払いの業務知識「売上を計上する月」：貸主の売上は、予約が成立した月ではなく、売上が決まった月の支払明細に計上する。
  // 貸主への支払いの業務知識「売上を計上する月」：取消時刻のある月。利用時間のある月ではない
  def monthOf(r: int): int = if (s.cancelled.get(r) > 0) s.cancelled.get(r) else r
  // 貸主への支払いの業務知識「売上」：取消済みの予約では、借主に返さなかった取消料だけが売上になる。
  // 貸主への支払いの業務知識「月次締めの後に利用不能になった予約の売上の訂正」：売上は、初めから0円として計上する。控除額は生まれない。
  // 貸主への支払いの業務知識「月次締めの後に利用不能になった予約の売上の訂正」：対象月の月次締めの時刻ちょうどかそれより後の利用不能の受付は、対象月の売上に反映しない。
  // m 月を対象月とする月次締めで計上する額。
  def netAt(r: int, m: int): int = if (s.cancelled.get(r) > 0) full(r) / 2
    else if (s.unusable.get(r) > 0 and s.unusable.get(r) <= m) 0 else full(r)
  // 貸主への支払いの業務知識「売上の訂正」：控除の対象は、その予約の売上から手数料を引いた、貸主に渡すはずだった額である。
  // 貸主への支払いの業務知識「月次締めの後に利用不能になった予約の売上の訂正」：対象月の月次締めの時刻ちょうどかそれより後の利用不能の受付は、対象月の売上に反映しない。
  // m 月分までに控除すべき額の合計。
  def owed(m: int): int = SALES.fold(0, (sum, r) =>
    if (s.unusable.get(r) > r and s.unusable.get(r) <= m) sum + full(r) else sum)
  // 作ってある支払明細の、控除額の合計。
  def deducted: int = s.books.foldl(0, (sum, b) => sum + b.deduct)
  // 貸主への支払いの業務知識「支払額の計算」：残った額を、支払額とする。
  pure def payable(b: Book): int = b.sales - b.deduct
  def firstPayable: bool = s.books.length() > 0 and payable(s.books[0]) > 0

  action init = s' = {
    now: 1, cancelled: SALES.mapBy(_ => 0), unusable: SALES.mapBy(_ => 0), reading: WORKERS.mapBy(_ => 0),
    closed: 0, lines: Set(), books: [], pay: WORKERS.mapBy(_ => "new"), paidAt: 0, told: SALES.mapBy(_ => 0),
    paidTimes: 0, byOther: false, refusedWrongly: false, acceptedWrongly: false, repeatWrongly: false,
  }
  // 貸主への支払いの業務知識「月次締めが遅れた場合」：月次締めが翌月1日0時に動かなかったときは、後で動いた時に、同じ対象月の分として月次締めをする。
  // 月次締めが遅れて、次の月に進んでいてもよい。
  action nextMonth = all { s.now < LAST, s' = s.with("now", s.now + 1) }
  action stutter = s' = s

  // 予約の業務知識「予約の取消し」：プロダクトが取消しを確定する時刻が、利用開始時刻より前である
  // 予約の取消し。予約の業務の操作である。
  action cancel(r: int): bool = all {
    r > 1, s.now <= startOf(r), s.cancelled.get(r) == 0, s.unusable.get(r) == 0,
    s' = s.with("cancelled", s.cancelled.set(r, s.now)),
  }
  // 利用不能の予約の業務連携「利用不能の受付」：利用不能の受付を確定する時刻が、予約の利用開始時刻より後である
  // 利用不能の予約の業務連携「利用不能の受付」：予約が取消済みではない
  // 利用不能の予約の業務連携「連携する事実と識別方法」：プロダクトは、一件の予約について、利用不能の合意を一度しか受け付けない。
  // 利用不能の受付。月の中の前後は区別しない。tells は、受け付けた時に、売上の訂正を貸主に知らせるか。
  action acceptBy(r: int, tells: bool): bool = all {
    s.now >= startOf(r), s.cancelled.get(r) == 0, s.unusable.get(r) == 0,
    s' = s.with("unusable", s.unusable.set(r, s.now)).with("told", if (tells) s.told.set(r, 1) else s.told),
  }
  // 貸主への支払いの業務知識「売上の訂正の知らせ」：同じ予約の利用不能の合意が再送されても、もう一度は知らせない。
  // もう受け付けた利用不能の合意の再送。tells は、もう一度知らせるか。
  action resend(r: int, tells: bool): bool = all {
    s.unusable.get(r) > 0, s.told.get(r) < 2,
    s' = if (tells) s.with("told", s.told.set(r, s.told.get(r) + 1)) else s,
  }
  // 貸主への支払いの業務知識「売上の訂正の知らせ」：対象月の月次締めの時刻ちょうどかそれより後に利用不能の合意を受け付けたら、プロダクトは、受け付けた時に、売上の訂正を貸主に知らせる。
  action acceptUnusable(r: int): bool = acceptBy(r, s.now > r)

  // 貸主への支払いの業務知識「月次締めの時刻」：プロダクトは、毎月1日0時に、前の月を対象月として月次締めをする。
  // 貸主への支払いの業務知識「月次締めが遅れた場合」：後の対象月の月次締めは、前の対象月の月次締めを終えてから行う。
  action startClose(w: int, from: int): bool = all {
    s.reading.get(w) == 0, s.now >= from, s' = s.with("reading", s.reading.set(w, s.closed + 1)),
  }
  // 貸主への支払いの永続化「保存の保証」：支払明細と、計上する売上のすべてと、控除額のすべて。途中で止まったら、一つも残さない。
  // 貸主への支払いの業務知識「支払額の計算」：未控除額があれば、合計から引く。引けるのは、合計が0円になるまでである。
  // 貸主への支払いの業務知識「支払額の計算」：まだ残っている未控除額は、次の支払明細へ繰り越す。
  // 一歩で残し、間に別の操作を入れない。net は計上する額、rest は未控除額である。
  action commitClose(w: int, targets: Set[int], net: int -> int, rest: int): bool = all {
    s.reading.get(w) > 0,
    val sales = targets.fold(0, (sum, r) => sum + net.get(r))
    val book = { month: s.reading.get(w), sales: sales, deduct: least(sales, rest) }
    s' = s.with("reading", s.reading.set(w, 0)).with("closed", s.reading.get(w)).with("books", s.books.append(book))
      .with("lines", s.lines.union(targets.map(r => { sale: r, book: s.books.length() + 1, month: book.month, net: net.get(r) }))),
  }
  // 貸主への支払いの永続化「操作の競合」：先に作った支払明細を残す。後の月次締めは、何も残さずに終える
  action dropClose(w: int): bool = all {
    s.reading.get(w) > 0, s.reading.get(w) <= s.closed, s' = s.with("reading", s.reading.set(w, 0)),
  }
  // 貸主への支払いの業務知識「月次締めの対象」：プロダクトは、対象月に売上が決まった予約のうち、まだどの支払明細にも計上していないものを、貸主ごとに集める。
  def targetsOf(m: int): Set[int] = SALES.filter(r => monthOf(r) == m)
  def netsOf(m: int): int -> int = SALES.mapBy(r => netAt(r, m))
  def restOf(m: int): int = owed(m) - deducted

  // ---- 支払時刻の記録。at は、運営担当者が伝えた支払時刻の月である ----
  // 答えの ALREADY は「もう記録されている」で、何も変えない。
  pure val YES = "yes"
  pure val NO = "no"
  pure val ALREADY = "already"
  // 検査に使う答え。下の判定の式を使わず、業務の文から別に書く。
  // 貸主への支払いの業務知識「支払いの記録」：プロダクトは、次の五つを満たせば、支払時刻を残す。
  pure def expectedPay(t: State, at: int): str = if (t.paidAt > 0) (if (at == t.paidAt) ALREADY else NO)
    else if (t.books.length() > 0 and t.books[0].sales > t.books[0].deduct and timeIn(2, 0) <= at and at <= timeIn(t.now, 1)) YES else NO
  pure def judged(t: State, expected: str, answer: str): State =
    t.with("refusedWrongly", t.refusedWrongly or (expected == YES and answer != YES))
     .with("acceptedWrongly", t.acceptedWrongly or (answer == YES and expected != YES))
     .with("repeatWrongly", t.repeatWrongly or ((expected == ALREADY) != (answer == ALREADY)))
  // 貸主への支払いの業務知識「支払いの記録」：同じ支払時刻がもう記録されていれば、断らずに、もう記録されていると答える
  // 同じ支払時刻が、もう記録されているか。
  def paySame(at: int): bool = s.paidTimes > 0 and s.paidAt == at
  // 貸主への支払いの業務知識「支払いの記録」：支払額が0円より大きい
  // 貸主への支払いの業務知識「支払いの記録」：別の支払時刻が、もう記録されていない
  def payOk: bool = firstPayable and s.paidTimes == 0
  // 貸主への支払いの業務知識「支払いの記録」：支払時刻が、対象月の月次締めの時刻より前ではない
  // 貸主への支払いの永続化「保存の保証」：月次締めの作業が遅れても、月次締めの時刻は翌月1日0時である。
  // 1月目の月次締めの時刻は、2月目の初めである。
  def afterClosing(at: int): bool = s.books.length() > 0 and monthIn(at) > s.books[0].month
  // 貸主への支払いの業務知識「支払いの記録」：支払時刻が、まだ来ていない時刻ではない
  // 貸主への支払いの業務知識「支払いの記録」：支払時刻が、対象月の月次締めの時刻より前ではない
  def inTime(at: int): bool = afterClosing(at) and monthIn(at) <= s.now
  // 支払済みの支払明細にも、支払額が0円の支払明細にも、記録の依頼は届く。
  action readPay(w: int): bool = all { s.books.length() > 0, s.pay.get(w) == "new",
    s' = s.with("pay", s.pay.set(w, if (payOk) "unpaid" else "other")) }
  // 貸主への支払いの永続化「操作の競合」：どの場合も、プロダクトは操作を一つずつ順に確定し、後の操作は、先に確定したものを確かめてから答える。
  // 貸主への支払いの永続化「保存の保証」：支払明細に計上した売上と控除額は変えない。
  action commitPay(w: int, at: int, answer: str): bool = all { Set("unpaid", "other").contains(s.pay.get(w)),
    val t = judged(s, expectedPay(s, at), answer).with("pay", s.pay.set(w, "done"))
    s' = if (answer == YES) t.with("paidAt", at).with("paidTimes", s.paidTimes + 1) else t }
  // 貸主への支払いの業務知識「支払いの記録」：記録する人が、運営担当者である
  // 運営担当者でない人が記録しようとする。
  action otherPay(at: int, answer: str): bool = all { s.paidTimes < 2,
    val t = judged(s, NO, answer)
    s' = if (answer == YES) t.with("paidAt", at).with("paidTimes", s.paidTimes + 1).with("byOther", true) else t }

  // ---- 今の決まり ----
  // 貸主への支払いの永続化「保存の保証」：その貸主の対象月の月次締めを、まだ終えていない。計上する売上が、どの支払明細にも計上されていない。
  // 貸主への支払いの永続化「保存の保証」：取消時刻と、利用不能の受付時刻は、月次締めの時刻より前である。
  action closeNow(w: int): bool = all { s.reading.get(w) == s.closed + 1,
    commitClose(w, targetsOf(s.reading.get(w)), netsOf(s.reading.get(w)), restOf(s.reading.get(w))) }
  pure def answerOf(same: bool, ok: bool): str = if (same) ALREADY else if (ok) YES else NO
  action payBy(w: int, at: int): bool = commitPay(w, at, answerOf(paySame(at), payOk and inTime(at)))
  action payNow(w: int, at: int): bool = any { payBy(w, at), otherPay(at, NO) }
  action events(r: int, w: int): bool = any { nextMonth, cancel(r), acceptUnusable(r), resend(r, false), dropClose(w), readPay(w), stutter }
  action step = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), startClose(w, s.closed + 2), closeNow(w), payNow(w, at) }
  }

  // 貸主への支払いの業務知識「常に成り立つ条件」：一件の売上は、一つの支払明細にだけ計上される。
  // 貸主への支払いの業務知識「売上を計上する月」：貸主の売上は、予約が成立した月ではなく、売上が決まった月の支払明細に計上する。
  // 月次締めを終えた対象月に決まった売上は、ちょうど一つの支払明細に計上される。月次締めを終えていない月の売上は、計上されていない。
  val saleOnOneBook = SALES.forall(r =>
    s.lines.filter(l => l.sale == r).size() == (if (monthOf(r) <= s.closed) 1 else 0))
  // 貸主への支払いの業務知識「月次締めの対象」：計上する売上も控除額も無い貸主にも、支払額0円の支払明細を作る。
  // 貸主への支払いの永続化「操作の競合」：先に作った支払明細を残す。後の月次締めは、何も残さずに終える
  val oneBookPerMonth = s.books.length() == s.closed and
    s.books.indices().forall(i => s.books[i].month == i + 1)
  // 貸主への支払いの業務知識「常に成り立つ条件」：支払明細の売上、手数料、控除額、支払額は、月次締めの後に書き換わらない。
  // 貸主への支払いの永続化「保存の保証」：取消時刻と、利用不能の受付時刻は、月次締めの時刻より前である。
  // 支払明細に計上した売上の額を、月次締めの時刻より前に決まったことだけから求めた額と比べる。
  val saleFixedAtClose = s.lines.forall(l => l.net == netAt(l.sale, l.month))
  // m 月分までに控除すべき額の合計。計上した売上のうち、計上した月より後に利用不能の合意を受け付けたものの額である。判定の式を使わず、支払明細から別に求める。
  def correctedBy(m: int): int = s.lines.fold(0, (sum, l) =>
    val at = s.unusable.get(l.sale)
    if (l.month < at and at <= m) sum + l.net else sum)
  // 貸主への支払いの業務知識「常に成り立つ条件」：未控除額は、控除し終えるまで無くならない。
  // 貸主への支払いの業務知識「売上の訂正」：控除の対象は、その予約の売上から手数料を引いた、貸主に渡すはずだった額である。
  // 貸主への支払いの業務知識「支払額の計算」：未控除額があれば、合計から引く。引けるのは、合計が0円になるまでである。
  // m 月分より前の支払明細で控除した額の合計。
  def deductedBefore(m: int): int = s.books.select(b => b.month < m).foldl(0, (sum, b) => sum + b.deduct)
  // どの月の控除額も、対象月の売上も、前の月までに控除しなかった額も超えず、どちらかに届くまで引いてある。前の月の支払明細がすべてできてから比べる。
  val deductedByRule = s.books.indices().forall(i =>
    val book = s.books[i]
    val left = correctedBy(book.month) - deductedBefore(book.month)
    1.to(book.month - 1).forall(m => s.books.select(b => b.month == m).length() > 0) implies
      book.deduct <= book.sales and book.deduct <= left and (book.deduct == book.sales or book.deduct == left))
  // 貸主への支払いの業務知識「売上の訂正の知らせ」：対象月の月次締めの時刻ちょうどかそれより後に利用不能の合意を受け付けたら、プロダクトは、受け付けた時に、売上の訂正を貸主に知らせる。
  // 貸主への支払いの業務知識「売上の訂正の知らせ」：同じ予約の利用不能の合意が再送されても、もう一度は知らせない。
  // 計上した売上が後で控除になる予約は一度だけ、ほかの予約は一度も、貸主に知らせていない。
  val toldWhenCorrected = s.lines.forall(l => s.told.get(l.sale) == (if (l.net > 0 and s.unusable.get(l.sale) > 0) 1 else 0))
  // 貸主への支払いの業務知識「支払いの記録」：別の支払時刻が、もう記録されていない
  // 支払時刻を記録する回数を数える。
  val paidOnce = s.paidTimes <= 1
  // 貸主への支払いの業務知識「支払いの記録」：支払額が0円より大きい
  val paidHasAmount = s.paidTimes > 0 implies firstPayable
  // 貸主への支払いの業務知識「支払いの記録」：支払時刻が、まだ来ていない時刻ではない
  val notFuture = s.paidAt <= timeIn(s.now, 1)
  // 貸主への支払いの業務知識「支払いの記録」：記録する人が、運営担当者である
  val onlyOperator = not(s.byOther)
  // 貸主への支払いの業務知識「支払いの記録」：支払時刻が、対象月の月次締めの時刻より前ではない
  val notBeforeClosing = s.paidTimes > 0 implies s.paidAt >= timeIn(2, 0)
  // 貸主への支払いの業務知識「支払いの記録」：プロダクトは、次の五つを満たせば、支払時刻を残す。
  // 貸主への支払いの永続化「保存の保証」：支払期限を過ぎた支払明細の、支払時刻の記録。
  // 条件がそろえば断らない。
  val noWrongRefusal = not(s.refusedWrongly)
  // 貸主への支払いの業務知識「支払いの記録」：プロダクトが記録を断ったとき、前に残した支払時刻は変わらない。
  // 条件が一つでも欠ければ受けない。
  val noWrongAccept = not(s.acceptedWrongly)

  // 貸主への支払いの業務知識「支払いの記録」：同じ支払時刻がもう記録されていれば、断らずに、もう記録されていると答える
  // 予約の永続化「保存の保証」：依頼の中身が違えば、同じ依頼とみなさない。
  // 同じ支払時刻がもう記録されている時に、そしてその時だけ、もう記録されていると答える。
  val noWrongRepeat = not(s.repeatWrongly)

  action closeMonth = nextMonth.then(startClose(1, s.closed + 2)).then(closeNow(1))
  def lastPayable: int = payable(s.books[s.books.length() - 1])
  run carryOverTest = init.then(nextMonth).then(acceptUnusable(1)).then(startClose(1, 2)).then(closeNow(1)).expect(lastPayable == 6)
    .then(closeMonth).expect(lastPayable == 0 and deducted == 4).then(closeMonth).expect(lastPayable == 6 and deducted == 6)
  // 一つの支払明細で控除しきれて、支払額が残る。
  run deductAtOnceTest = init.then(closeMonth).then(cancel(3)).then(acceptUnusable(1)).then(closeMonth)
    .expect(s.books[1] == { month: 2, sales: 8, deduct: 6 } and lastPayable == 2 and s.books[0].sales == 6 and restOf(2) == 0)
    .then(closeMonth).expect(s.books[2].deduct == 0)
  run cancelMonthTest = init.then(cancel(3)).then(closeMonth).expect(lastPayable == 10)
    .then(closeMonth).then(closeMonth).expect(s.books[2].sales == 0)
  run emptyMonthTest = init.then(4.reps(_ => closeMonth)).expect(s.books.length() == 4 and s.books[3] == { month: 4, sales: 0, deduct: 0 })
  run receiptBeforeCloseTest = init.then(acceptUnusable(1)).then(closeMonth).expect(lastPayable == 0 and owed(1) == 0)
  // 利用終了時刻の月より前の月に利用不能の合意を受け付けると、未控除額は生まれず、売上が0円で計上される。
  run receiptBeforeEndTest = init.then(acceptUnusable(2)).then(closeMonth).then(closeMonth).expect(s.books[1].sales == 0 and owed(2) == 0)
  // 月次締めが二か月遅れても、利用不能の合意を受け付けた月の順に扱う。
  run lateCloseTest = init.then(2.reps(_ => nextMonth)).then(acceptUnusable(1)).then(startClose(1, 2)).then(closeNow(1))
    .then(startClose(1, 3)).then(closeNow(1)).expect(s.books[0].sales == 6 and s.books[1].deduct == 0)
    .then(closeMonth).expect(s.books[2].deduct == 6 and lastPayable == 2)
  // 1月分の月次締めが遅れている間に受け付けても、売上の訂正を知らせる。月次締めの時刻より前の受付では知らせない。
  run tellTest = init.then(acceptUnusable(2)).then(nextMonth).then(acceptUnusable(1)).expect(s.told == Map(1 -> 1, 2 -> 0, 3 -> 0) and s.closed == 0)
    .then(startClose(1, 2)).then(closeNow(1)).then(closeMonth).expect(toldWhenCorrected)
  // 月次締めの後に受け付けた利用不能の合意が、同じ月と次の月に再送される。知らせるのは一度だけである。
  run resendTest = init.then(closeMonth).then(acceptUnusable(1)).then(resend(1, false)).then(closeMonth).then(resend(1, false))
    .expect(s.told.get(1) == 1 and s.unusable.get(1) == 2 and toldWhenCorrected)
  run twoClosersTest = init.then(nextMonth).then(startClose(1, 2)).then(startClose(2, 2)).then(closeNow(1))
    .then(dropClose(2)).expect(s.books.length() == 1)
  run twoRecordsTest = init.then(closeMonth).then(readPay(1)).then(readPay(2)).then(payBy(1, timeIn(2, 0)))
    .then(payBy(2, timeIn(2, 0))).expect(s.paidTimes == 1)
  // 支払時刻を記録し終えた後の月に、同じ支払時刻の記録が初めて届く。
  run samePayTest = init.then(closeMonth).then(readPay(1)).then(payBy(1, timeIn(2, 0))).then(nextMonth).then(readPay(2))
    .then(payBy(2, timeIn(2, 0))).expect(s.paidTimes == 1 and s.paidAt == timeIn(2, 0) and noWrongRepeat)
  // 貸主への支払いの永続化の BDD-PAYOUT-014。同じ月の別の支払時刻の記録は断る。
  run otherTimePayTest = init.then(closeMonth).then(readPay(1)).then(readPay(2)).then(payBy(1, timeIn(2, 0)))
    .then(payBy(2, timeIn(2, 1))).expect(s.paidTimes == 1 and s.paidAt == timeIn(2, 0) and noWrongRepeat and noWrongAccept)
  run zeroAmountTest = init.then(acceptUnusable(1)).then(closeMonth).then(readPay(1)).then(payBy(1, timeIn(2, 0)))
    .expect(s.paidTimes == 0 and s.pay.get(1) == "done")
  run futureRecordTest = init.then(closeMonth).then(readPay(1)).then(payBy(1, timeIn(3, 0))).expect(s.paidTimes == 0)
  // 月次締めの時刻より前の時刻を支払時刻とする記録を断り、月次締めの時刻から後の月の記録は受ける。
  run beforeClosingTest = init.then(closeMonth).then(readPay(1)).then(readPay(2))
    .then(payBy(1, timeIn(1, 1))).expect(s.paidTimes == 0)
    .then(payBy(2, timeIn(2, 0))).expect(s.paidAt == timeIn(2, 0))
}
