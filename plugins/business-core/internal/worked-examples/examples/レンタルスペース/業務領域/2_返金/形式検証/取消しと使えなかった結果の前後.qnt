// 取消し、利用開始、使えなかった結果の受付がどう前後しても、一つの予約の返金が一つに決まり、返した記録も一つだけ残るかを調べる。
// 検証する資料：返金の永続化の「保存の保証」「操作が重なったとき」、返金の業務知識の「取り消した時刻で返す額が変わる」。
// 利用料は2とする。取消料の50%は1になる。
module refund_once {
  pure val FEE = 2
  pure val OPERATORS = Set(1, 2)      // 運営の二人。同じ結果の受付も、返した記録も、二人が重ねて行う
  // 時刻は四つに分ける。
  pure val SEVEN_DAYS = 0             // 開始の7日前まで（ちょうどを含む）
  pure val WITHIN_SEVEN = 1           // 7日前を過ぎてから、開始より前
  pure val START = 2                  // 開始ちょうど
  pure val AFTER_START = 3            // 開始より後

  var now: int
  var cancelReadAt: int               // 取消しを確かめた時刻。まだなら -1
  var cancelledAt: int                // 取り消した時刻。取り消していなければ -1
  var resultState: int -> str         // new（まだ）、ok（受け付けられると読んだ）、done（済んだ）
  var unusable: bool                  // 使えなかった結果を受け付けたか
  var refunds: List[int]              // 返すと決めた額。決めるたびに一つ増える
  var payState: int -> str            // new（まだ）、ok（まだ返していないと読んだ）、done（済んだ）
  var paidTimes: int                  // 返したと記録した回数

  action init = all {
    now' = SEVEN_DAYS, cancelReadAt' = -1, cancelledAt' = -1,
    resultState' = OPERATORS.mapBy(_ => "new"), unusable' = false, refunds' = [],
    payState' = OPERATORS.mapBy(_ => "new"), paidTimes' = 0,
  }
  action keepCancel = all { cancelReadAt' = cancelReadAt, cancelledAt' = cancelledAt }
  action keepPay = all { payState' = payState, paidTimes' = paidTimes }
  action keepResult = all { resultState' = resultState, unusable' = unusable }

  action advance = all { now < AFTER_START, now' = now + 1, keepCancel, keepResult, keepPay, refunds' = refunds }
  action readCancel = all {
    now < START, cancelReadAt == -1, cancelReadAt' = now, cancelledAt' = cancelledAt,
    now' = now, keepResult, keepPay, refunds' = refunds,
  }
  pure def refundFor(at: int): int = if (at == SEVEN_DAYS) FEE else FEE - 1
  // 取消しと返す額は、一緒に確定する。at は取消しができるかに、feeAt は取消料に使う時刻である。
  action commitCancel(at: int, feeAt: int): bool = all {
    cancelReadAt != -1, cancelledAt == -1, at < START,
    cancelledAt' = now, cancelReadAt' = cancelReadAt, now' = now, keepResult, keepPay,
    refunds' = refunds.append(refundFor(feeAt)),
  }
  val acceptable = now == AFTER_START and cancelledAt == -1 and not(unusable)
  action readResult(op: int): bool = all {
    now == AFTER_START, resultState.get(op) == "new", acceptable, resultState' = resultState.set(op, "ok"),
    unusable' = unusable, now' = now, keepCancel, keepPay, refunds' = refunds,
  }
  // 結果の受付と、全額を返す決定は、一緒に確定する。
  action commitResult(op: int, accept: bool): bool = all {
    resultState.get(op) == "ok", resultState' = resultState.set(op, "done"),
    unusable' = (unusable or accept), refunds' = if (accept) refunds.append(FEE) else refunds,
    now' = now, keepCancel, keepPay,
  }
  // 返したことの記録。まだ返していないと読んでから、確定する。
  action readPay(op: int): bool = all {
    refunds.length() > 0, paidTimes == 0, payState.get(op) == "new", payState' = payState.set(op, "ok"),
    paidTimes' = paidTimes, now' = now, keepCancel, keepResult, refunds' = refunds,
  }
  action commitPay(op: int, accept: bool): bool = all {
    payState.get(op) == "ok", payState' = payState.set(op, "done"),
    paidTimes' = if (accept) paidTimes + 1 else paidTimes, now' = now, keepCancel, keepResult, refunds' = refunds,
  }
  action stutter = all { now' = now, keepCancel, keepResult, keepPay, refunds' = refunds }

  action step = {
    nondet op = OPERATORS.oneOf()
    any { advance, readCancel, commitCancel(now, now), readResult(op), commitResult(op, acceptable),
      readPay(op), commitPay(op, paidTimes == 0), stutter }
  }

  // 一つの予約が、取消しと使えなかった結果の両方の扱いにならない。
  val oneGround = not(cancelledAt != -1 and unusable)
  // 返金は一度だけ決まる。
  val oneRefund = refunds.length() <= 1
  // 返したと記録するのは、一度だけである。
  val paidOnce = paidTimes <= 1
  // 返す額は、使えなければ全額、取消しなら取り消した時刻で決まる額である。
  val refundMatchesGround = refunds.length() == 1 implies
    refunds[0] == (if (unusable) FEE else refundFor(cancelledAt))

  run cancelTest = init.then(advance).then(readCancel).then(commitCancel(now, now))
    .expect(refunds == [1])
  run unusableTest = init.then(3.reps(_ => advance)).then(readResult(1)).then(commitResult(1, acceptable))
    .expect(refunds == [2])
  run cancelAfterStartTest = init.then(advance).then(readCancel).then(advance).then(commitCancel(now, now)).fail()
  run twoResultsReadTest = init.then(3.reps(_ => advance)).then(readResult(1)).then(readResult(2))
    .then(commitResult(1, acceptable)).then(commitResult(2, acceptable)).expect(refunds == [2])
  run crossSevenDaysTest = init.then(readCancel).then(advance).then(commitCancel(now, now)).expect(refunds == [1])
  run payOnceTest = init.then(readCancel).then(commitCancel(now, now)).then(readPay(1)).then(readPay(2))
    .then(commitPay(1, paidTimes == 0)).then(commitPay(2, paidTimes == 0)).expect(refunds == [2] and paidTimes == 1)
}
