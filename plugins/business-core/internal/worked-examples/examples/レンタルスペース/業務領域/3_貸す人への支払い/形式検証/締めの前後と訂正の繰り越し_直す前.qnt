// 締め、訂正、支払った記録で、決まりの条件を一つずつ外したもの。
module payout_closing_before {
  import payout_closing.* from "./締めの前後と訂正の繰り越し"

  action start(w: int): bool = startClose(w, s.closed + 2)
  // O1 ① 月が終わる前に締める。
  // 破れる性質：saleFixedAtClose
  action stepCloseEarly = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), startClose(w, s.closed + 1), closeNow(w), payNow(w, at) }
  }
  // O1 ② すでに締めた月かを、確定する時に確かめ直さない。
  // 破れる性質：oneBookPerMonth と saleOnOneBook
  action stepCloseByOldView = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.books.length() < 5,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(s.reading.get(w)), restOf(s.reading.get(w))) } }
  }
  // 取り消した予約を、取り消した月と、終わるはずだった月の両方に載せる。
  // 破れる性質：saleOnOneBook
  action stepCountEndToo = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)).union(Set(s.reading.get(w)).intersect(SALES)), netsOf(s.reading.get(w)), restOf(s.reading.get(w))) } }
  }
  // 受け付けた時刻を見ずに、締めの作業の時に届いている結果をすべて使う。
  // 破れる性質：saleFixedAtClose
  action stepUseAllReceipts = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(LAST), restOf(s.reading.get(w))) } }
  }
  // 引ききれなかった額を、次の明細へ繰り越さない。
  // 破れる性質：noPayWhileOwed
  action stepForgetRest = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(s.reading.get(w)), owed(s.reading.get(w)) - owed(s.closed)) } }
  }
  // すでに引いた額を除かずに、訂正の全部をまた引く。
  // 破れる性質：neverOverDeducted
  action stepDeductAgain = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(s.reading.get(w)), owed(s.reading.get(w))) } }
  }
  // 売上も訂正も無い月には、明細を作らない。
  // 破れる性質：oneBookPerMonth
  action stepSkipEmptyMonth = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), payNow(w, at),
      all { s.reading.get(w) == s.closed + 1, if (targetsOf(s.reading.get(w)) == Set() and restOf(s.reading.get(w)) == 0)
        s' = s.with("reading", s.reading.set(w, 0)).with("closed", s.reading.get(w)) else closeNow(w) } }
  }
  // 締めた後に使えなかったと決まったら、前の明細の売上を0に書き換える。
  // 破れる性質：saleFixedAtClose
  action stepRewriteBook = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), payNow(w, at), all {
      s.now >= startOf(r), s.cancelled.get(r) == 0, s.unusable.get(r) == 0,
      s' = s.with("unusable", s.unusable.set(r, s.now))
        .with("lines", s.lines.map(l => if (l.sale == r) l.with("net", 0) else l)) } }
  }
  // O2 ① 運営でない人の記録も受ける。
  // 破れる性質：onlyOperator
  action stepPayByOther = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), otherPay(at, if (payOk and inTime(at)) YES else NO) }
  }
  // O2 ② 支払う額が0円の明細にも、記録を受ける。
  // 破れる性質：paidHasAmount
  action stepPayZero = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(paySame(at), s.paidTimes == 0 and inTime(at))),
      all { s.books.length() > 0, s.paidTimes == 0, s.pay.get(w) == "new", s' = s.with("pay", s.pay.set(w, "ok")) } }
  }
  // O2 ③ まだ記録が無いかを、見た時の答えで決める。
  // 破れる性質：paidOnce
  action stepPayByOldView = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, if (inTime(at)) YES else NO) }
  }
  // O2 ④ まだ来ていない時刻に支払ったという記録も受ける。
  // 破れる性質：notFuture
  action stepPayFuture = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(paySame(at), payOk and afterClosing(at))) }
  }
  // O2 ⑤ その月を締める時刻より前に支払ったという記録も受ける。
  // 破れる性質：notBeforeClosing
  action stepPayBeforeClosing = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(paySame(at), payOk and at <= s.now)) }
  }
  // 後から訂正が生まれたら、前の明細の支払いの記録を断る。
  // 破れる性質：noWrongRefusal
  action stepHoldPay = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(paySame(at), payOk and inTime(at) and owed(s.now) == 0)) }
  }
  // A4 同じ時刻に支払ったという記録を断る。
  // 破れる性質：noWrongRepeat
  action stepRefuseSamePay = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, if (payOk and inTime(at)) YES else NO) }
  }
  // A4 違う時刻に支払ったという記録にも、もう記録されていると答える。
  // 破れる性質：noWrongRepeat
  action stepAnswerAnyPay = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(s.paidTimes > 0, payOk and inTime(at))) }
  }
}
