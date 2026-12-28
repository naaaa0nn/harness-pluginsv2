// 月次締め、控除、支払時刻の記録で、決まりの条件を一つずつ外したもの。
module payout_closing_before {
  import payout_closing.* from "./締めの前後と訂正の繰り越し"

  action start(w: int): bool = startClose(w, s.closed + 2)
  // O1 ① 対象月が終わる前に月次締めを行う。
  // 破れる性質：saleFixedAtClose
  action stepCloseEarly = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), startClose(w, s.closed + 1), closeNow(w), payNow(w, at) }
  }
  // O1 ② 月次締めを終えた対象月かを、確定する時に確かめ直さない。
  // 破れる性質：oneBookPerMonth と saleOnOneBook
  action stepCloseByOldView = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.books.length() < 5,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(s.reading.get(w)), restOf(s.reading.get(w))) } }
  }
  // 取消料を、取消時刻の月と、利用終了時刻の月の両方に計上する。
  // 破れる性質：saleOnOneBook
  action stepCountEndToo = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)).union(Set(s.reading.get(w)).intersect(SALES)), netsOf(s.reading.get(w)), restOf(s.reading.get(w))) } }
  }
  // 利用不能の受付時刻を見ずに、月次締めの作業の時に届いている利用不能の合意をすべて反映する。
  // 破れる性質：saleFixedAtClose
  action stepUseAllReceipts = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(LAST), restOf(s.reading.get(w))) } }
  }
  // 控除しきれない未控除額を、次の支払明細へ繰り越さない。
  // 破れる性質：noPayWhileOwed
  action stepForgetRest = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(s.reading.get(w)), owed(s.reading.get(w)) - owed(s.closed)) } }
  }
  // すでに控除した額を除かずに、控除すべき額の全部をまた控除する。
  // 破れる性質：neverOverDeducted
  action stepDeductAgain = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(s.reading.get(w)), owed(s.reading.get(w))) } }
  }
  // 売上も控除も無い対象月には、支払明細を作らない。
  // 破れる性質：oneBookPerMonth
  action stepSkipEmptyMonth = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), payNow(w, at),
      all { s.reading.get(w) == s.closed + 1, if (targetsOf(s.reading.get(w)) == Set() and restOf(s.reading.get(w)) == 0)
        s' = s.with("reading", s.reading.set(w, 0)).with("closed", s.reading.get(w)) else closeNow(w) } }
  }
  // 月次締めの後に利用不能の合意を受け付けたら、前の支払明細の売上を0に書き換える。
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
  // O2 ① 運営担当者でない人の記録も受ける。
  // 破れる性質：onlyOperator
  action stepPayByOther = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), otherPay(at, if (payOk and inTime(at)) YES else NO) }
  }
  // O2 ② 支払額が0円の支払明細にも、支払時刻の記録を受ける。
  // 破れる性質：paidHasAmount
  action stepPayZero = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(paySame(at), s.paidTimes == 0 and inTime(at))),
      all { s.books.length() > 0, s.paidTimes == 0, s.pay.get(w) == "new", s' = s.with("pay", s.pay.set(w, "ok")) } }
  }
  // O2 ③ 支払時刻がまだ記録されていないかを、先に確かめた答えで決める。
  // 破れる性質：paidOnce
  action stepPayByOldView = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, if (inTime(at)) YES else NO) }
  }
  // O2 ④ まだ来ていない時刻を支払時刻とする記録も受ける。
  // 破れる性質：notFuture
  action stepPayFuture = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(paySame(at), payOk and afterClosing(at))) }
  }
  // O2 ⑤ 対象月の月次締めの時刻より前の時刻を支払時刻とする記録も受ける。
  // 破れる性質：notBeforeClosing
  action stepPayBeforeClosing = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(paySame(at), payOk and at <= s.now)) }
  }
  // 後から売上の訂正が必要になったら、前の支払明細の支払時刻の記録を断る。
  // 破れる性質：noWrongRefusal
  action stepHoldPay = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(paySame(at), payOk and inTime(at) and owed(s.now) == 0)) }
  }
  // A4 同じ支払時刻の記録を断る。
  // 破れる性質：noWrongRepeat
  action stepRefuseSamePay = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, if (payOk and inTime(at)) YES else NO) }
  }
  // A4 違う支払時刻の記録にも、もう記録されていると答える。
  // 破れる性質：noWrongRepeat
  action stepAnswerAnyPay = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = 1.to(s.now + 1).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(s.paidTimes > 0, payOk and inTime(at))) }
  }
}
