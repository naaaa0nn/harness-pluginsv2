// 締めの前後と訂正の繰り越しから、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module payout_closing_before {
  import payout_closing.* from "./締めの前後と訂正の繰り越し"

  action start(w: int): bool = startClose(w, s.closed + 2)
  // 貸主への支払いの業務知識「月次締めの時刻」：プロダクトは、毎月1日0時に、前の月を対象月として月次締めをする。
  // 対象月が終わる前に月次締めを行う。
  // 破れる性質：saleFixedAtClose
  action stepCloseEarly = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), startClose(w, s.closed + 1), closeNow(w), payNow(w, at) }
  }
  // 貸主への支払いの永続化「保存の保証」：その貸主の対象月の月次締めを、まだ終えていない。計上する売上が、どの支払明細にも計上されていない。
  // 月次締めを終えた対象月かを、確定する時に確かめ直さない。
  // 破れる性質：oneBookPerMonth と saleOnOneBook
  action stepCloseByOldView = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.books.length() < 5,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(s.reading.get(w)), restOf(s.reading.get(w))) } }
  }
  // 貸主への支払いの業務知識「売上を計上する月」：取消時刻のある月。利用時間のある月ではない
  // 取消料を、取消時刻の月と、利用終了時刻の月の両方に計上する。
  // 破れる性質：saleOnOneBook
  action stepCountEndToo = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)).union(Set(s.reading.get(w)).intersect(SALES)), netsOf(s.reading.get(w)), restOf(s.reading.get(w))) } }
  }
  // 貸主への支払いの業務知識「月次締めの後に利用不能になった予約の売上の訂正」：対象月の月次締めの時刻ちょうどかそれより後の利用不能の受付は、対象月の売上に反映しない。
  // 利用不能の受付時刻を見ずに、月次締めの作業の時に届いている利用不能の合意をすべて反映する。
  // 破れる性質：saleFixedAtClose
  action stepUseAllReceipts = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(LAST), restOf(s.reading.get(w))) } }
  }
  // 月の順を問わず、まだ支払明細の無い対象月の月次締めをする。
  action closeAny(w: int, m: int, rest: int): bool = any {
    all { s.reading.get(w) == 0, m < s.now, s' = s.with("reading", s.reading.set(w, m)) },
    all { s.reading.get(w) == m, s.books.select(b => b.month == m).length() == 0,
      commitClose(w, targetsOf(m), netsOf(m), rest) },
  }
  // 貸主への支払いの業務知識「月次締めが遅れた場合」：後の対象月の月次締めは、前の対象月の月次締めを終えてから行う。
  // 前の対象月の月次締めを待たず、未控除額は、前の対象月の支払明細で控除した額だけを除いて求める。
  // 破れる性質：deductedByRule
  action stepAnyOrderByEarlier = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet m = 1.to(LAST).oneOf()
    any { events(r, w), closeAny(w, m, owed(m) - deductedBefore(m)) }
  }
  // 貸主への支払いの業務知識「月次締めが遅れた場合」：後の対象月の月次締めは、前の対象月の月次締めを終えてから行う。
  // 前の対象月の月次締めを待たず、未控除額は、作ってある支払明細で控除した額をすべて除いて求める。
  // 破れる性質：deductedByRule
  action stepAnyOrderByAll = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet m = 1.to(LAST).oneOf()
    any { events(r, w), closeAny(w, m, if (restOf(m) > 0) restOf(m) else 0) }
  }
  // 貸主への支払いの業務知識「支払額の計算」：まだ残っている未控除額は、次の支払明細へ繰り越す。
  // 控除しきれない未控除額を、次の支払明細へ繰り越さない。
  // 破れる性質：deductedByRule
  action stepForgetRest = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(s.reading.get(w)), owed(s.reading.get(w)) - owed(s.closed)) } }
  }
  // 貸主への支払いの業務知識「売上の訂正」：控除の対象は、その予約の売上から手数料を引いた、貸主に渡すはずだった額である。
  // すでに控除した額を除かずに、控除すべき額の全部をまた控除する。
  // 破れる性質：deductedByRule
  action stepDeductAgain = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(s.reading.get(w)), owed(s.reading.get(w))) } }
  }
  // 貸主への支払いの業務知識「月次締めの後に利用不能になった予約の売上の訂正」：プロダクトは、利用不能の受付時刻が属する月の支払明細から控除を始める。
  // 利用不能の受付時刻を見ずに、月次締めの作業の時に届いている利用不能の合意をすべて控除に使う。
  // 破れる性質：deductedByRule
  action stepDeductEarly = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), payNow(w, at), all { s.reading.get(w) == s.closed + 1,
      commitClose(w, targetsOf(s.reading.get(w)), netsOf(s.reading.get(w)), restOf(s.now)) } }
  }
  // 貸主への支払いの業務知識「月次締めの対象」：計上する売上も控除額も無い貸主にも、支払額0円の支払明細を作る。
  // 売上も控除も無い対象月には、支払明細を作らない。
  // 破れる性質：oneBookPerMonth
  action stepSkipEmptyMonth = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), payNow(w, at),
      all { s.reading.get(w) == s.closed + 1, if (targetsOf(s.reading.get(w)) == Set() and restOf(s.reading.get(w)) == 0)
        s' = s.with("reading", s.reading.set(w, 0)).with("closed", s.reading.get(w)) else closeNow(w) } }
  }
  // 貸主への支払いの業務知識「常に成り立つ条件」：支払明細の売上、手数料、控除額、支払額は、月次締めの後に書き換わらない。
  // 月次締めの後に利用不能の合意を受け付けたら、前の支払明細の売上を0に書き換える。
  // 破れる性質：saleFixedAtClose
  action stepRewriteBook = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), closeNow(w), payNow(w, at), all {
      s.now >= startOf(r), s.cancelled.get(r) == 0, s.unusable.get(r) == 0,
      s' = s.with("unusable", s.unusable.set(r, s.now))
        .with("lines", s.lines.map(l => if (l.sale == r) l.with("net", 0) else l)) } }
  }
  // 貸主への支払いの業務知識「売上の訂正の知らせ」：対象月の月次締めの時刻ちょうどかそれより後に利用不能の合意を受け付けたら、プロダクトは、受け付けた時に、売上の訂正を貸主に知らせる。
  // 月次締めの時刻ではなく、月次締めの作業が終わったかどうかで、知らせるかを決める。
  // 破れる性質：toldWhenCorrected
  action stepTellByClosed = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { nextMonth, cancel(r), acceptBy(r, s.closed >= r), dropClose(w), readPay(w), stutter, start(w), closeNow(w), payNow(w, at) }
  }
  // 貸主への支払いの業務知識「売上の訂正の知らせ」：同じ予約の利用不能の合意が再送されても、もう一度は知らせない。
  // 再送された利用不能の合意でも、対象月の月次締めの時刻を過ぎていれば知らせる。
  // 破れる性質：toldWhenCorrected
  action stepTellAgain = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), closeNow(w), payNow(w, at), resend(r, s.now > r) }
  }
  // 貸主への支払いの業務知識「支払いの記録」：記録する人が、運営担当者である
  // 運営担当者でない人の記録も受ける。
  // 破れる性質：onlyOperator
  action stepPayByOther = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), closeNow(w), otherPay(at, if (payOk and inTime(at)) YES else NO) }
  }
  // 貸主への支払いの業務知識「支払いの記録」：支払額が0円より大きい
  // 支払額が0円の支払明細にも、支払時刻の記録を受ける。
  // 破れる性質：paidHasAmount
  action stepPayZero = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(paySame(at), s.paidTimes == 0 and inTime(at))) }
  }
  // 貸主への支払いの永続化「操作の競合」：先に残した支払時刻を残す。別の支払時刻の記録は断り、同じ支払時刻の記録には、もう記録されていると答える
  // 支払時刻がまだ記録されていないかを、先に確かめた答えで決める。
  // 破れる性質：paidOnce
  action stepPayByOldView = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, if (s.pay.get(w) == "unpaid" and inTime(at)) YES else NO) }
  }
  // 貸主への支払いの業務知識「支払いの記録」：支払時刻が、まだ来ていない時刻ではない
  // まだ来ていない時刻を支払時刻とする記録も受ける。
  // 破れる性質：notFuture
  action stepPayFuture = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(paySame(at), payOk and afterClosing(at))) }
  }
  // 貸主への支払いの業務知識「支払いの記録」：支払時刻が、対象月の月次締めの時刻より前ではない
  // 対象月の月次締めの時刻より前の時刻を支払時刻とする記録も受ける。
  // 破れる性質：notBeforeClosing
  action stepPayBeforeClosing = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(paySame(at), payOk and monthIn(at) <= s.now)) }
  }
  // 貸主への支払いの業務知識「支払明細の状態」：後で売上の訂正が生まれても、支払済みの支払明細は未払いに戻らない。
  // 貸主への支払いの業務知識「誤解しやすい点」：運営担当者は、支払明細のとおりに支払う。
  // 後から売上の訂正が必要になったら、前の支払明細の支払時刻の記録を断る。
  // 破れる性質：noWrongRefusal
  action stepHoldPay = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(paySame(at), payOk and inTime(at) and owed(s.now) == 0)) }
  }
  // 貸主への支払いの業務知識「支払いの記録」：同じ支払時刻がもう記録されていれば、断らずに、もう記録されていると答える
  // 同じ支払時刻の記録を断る。
  // 破れる性質：noWrongRepeat
  action stepRefuseSamePay = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, if (payOk and inTime(at)) YES else NO) }
  }
  // 貸主への支払いの業務知識「支払いの記録」：別の支払時刻が、もう記録されていない
  // 違う支払時刻の記録にも、もう記録されていると答える。
  // 破れる性質：noWrongRepeat
  action stepAnswerAnyPay = {
    nondet r = SALES.oneOf()
    nondet w = WORKERS.oneOf()
    nondet at = timeIn(1, 0).to(timeIn(s.now + 1, 1)).oneOf()
    any { events(r, w), start(w), closeNow(w), commitPay(w, at, answerOf(s.paidTimes > 0, payOk and inTime(at))) }
  }
}
