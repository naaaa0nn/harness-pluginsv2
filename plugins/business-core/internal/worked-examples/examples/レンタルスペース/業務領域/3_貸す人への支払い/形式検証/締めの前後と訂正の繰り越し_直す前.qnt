// 締めと訂正で、決まりの条件を一つずつ外したもの。
module payout_closing_before {
  import payout_closing.* from "./締めの前後と訂正の繰り越し"

  // すでに締めた月かを、確定する時に確かめ直さない。
  // 破れる性質：saleOnce
  action stepCloseByOldView = {
    nondet r = SALES.oneOf()
    nondet w = Set(1, 2).oneOf()
    any { events(r, w), commitPay(w, paidTimes == 0), commitClose(w, targetsOf(reading.get(w)), netsOf(reading.get(w)), owed(reading.get(w)) - deducted) }
  }
  // 取り消した予約を、取り消した月と、終わるはずだった月の両方に載せる。
  // 破れる性質：saleOnce
  action stepCountEndToo = {
    nondet r = SALES.oneOf()
    nondet w = Set(1, 2).oneOf()
    any { events(r, w), commitPay(w, paidTimes == 0), all { reading.get(w) == closed + 1,
      commitClose(w, targetsOf(reading.get(w)).union(Set(reading.get(w)).intersect(SALES)), netsOf(reading.get(w)), owed(reading.get(w)) - deducted) } }
  }
  // 受付時刻を見ずに、締めの作業の時に届いている結果をすべて使う。
  // 破れる性質：netByReceipt
  action stepUseAllReceipts = {
    nondet r = SALES.oneOf()
    nondet w = Set(1, 2).oneOf()
    any { events(r, w), commitPay(w, paidTimes == 0), all { reading.get(w) == closed + 1,
      commitClose(w, targetsOf(reading.get(w)), netsOf(LAST), owed(reading.get(w)) - deducted) } }
  }
  // 引ききれなかった額を、次の明細へ繰り越さない。
  // 破れる性質：noPayWhileOwed
  action stepForgetRest = {
    nondet r = SALES.oneOf()
    nondet w = Set(1, 2).oneOf()
    any { events(r, w), commitPay(w, paidTimes == 0), all { reading.get(w) == closed + 1,
      commitClose(w, targetsOf(reading.get(w)), netsOf(reading.get(w)), owed(reading.get(w)) - owed(closed)) } }
  }
  // すでに引いた額を除かずに、訂正額の全部をまた引く。
  // 破れる性質：neverOverDeducted
  action stepDeductAgain = {
    nondet r = SALES.oneOf()
    nondet w = Set(1, 2).oneOf()
    any { events(r, w), commitPay(w, paidTimes == 0), all { reading.get(w) == closed + 1,
      commitClose(w, targetsOf(reading.get(w)), netsOf(reading.get(w)), owed(reading.get(w))) } }
  }
  // 支払ったことを、まだ支払っていないと読んだまま記録する。
  // 破れる性質：paidOnce
  action stepPayByOldView = {
    nondet r = SALES.oneOf()
    nondet w = Set(1, 2).oneOf()
    any { events(r, w), closeByRule(w), commitPay(w, true) }
  }
}
