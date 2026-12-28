// 取消し、使えなかった結果の受付、返した記録で、決まりの条件を一つずつ外したもの。
module refund_once_before {
  import refund_once.* from "./取消しと使えなかった結果の前後"

  // 取消しを、確かめた時刻のまま、開始の後でも成立させる。
  // 破れる性質：oneGround
  action stepCancelByOldTime = {
    nondet op = OPERATORS.oneOf()
    any { advance, readCancel, commitCancel(cancelReadAt, cancelReadAt), readResult(op), commitResult(op, acceptable),
      readPay(op), commitPay(op, paidTimes == 0), stutter }
  }
  // 取り消した予約についても、使えなかった結果を受け付ける。
  action readAnyResult(op: int): bool = all {
    now == AFTER_START, resultState.get(op) == "new", resultState' = resultState.set(op, "ok"),
    unusable' = unusable, now' = now, keepCancel, keepPay, refunds' = refunds,
  }
  // 破れる性質：oneGround
  action stepResultAfterCancel = {
    nondet op = OPERATORS.oneOf()
    any { advance, readCancel, commitCancel(now, now), readAnyResult(op), commitResult(op, not(unusable)),
      readPay(op), commitPay(op, paidTimes == 0), stutter }
  }
  // 結果を、まだ受け付けていないと読んだまま確定する。
  // 破れる性質：oneRefund
  action stepResultByOldView = {
    nondet op = OPERATORS.oneOf()
    any { advance, readCancel, commitCancel(now, now), readResult(op), commitResult(op, true),
      readPay(op), commitPay(op, paidTimes == 0), stutter }
  }
  // 取消料を、取消しを確定する時刻でなく、手続きを始めた時刻で決める。
  // 破れる性質：refundMatchesGround
  action stepFeeByReadTime = {
    nondet op = OPERATORS.oneOf()
    any { advance, readCancel, commitCancel(now, cancelReadAt), readResult(op), commitResult(op, acceptable),
      readPay(op), commitPay(op, paidTimes == 0), stutter }
  }
  // 返したことを、まだ返していないと読んだまま記録する。
  // 破れる性質：paidOnce
  action stepPayByOldView = {
    nondet op = OPERATORS.oneOf()
    any { advance, readCancel, commitCancel(now, now), readResult(op), commitResult(op, acceptable),
      readPay(op), commitPay(op, true), stutter }
  }
}
