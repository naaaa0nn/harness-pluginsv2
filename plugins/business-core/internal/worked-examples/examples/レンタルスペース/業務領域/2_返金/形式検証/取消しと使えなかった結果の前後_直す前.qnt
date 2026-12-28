// 取消し、利用不能の受付、返金時刻の記録で、決まりの条件を一つずつ外したもの。
module refund_once_before {
  import refund_once.* from "./取消しと使えなかった結果の前後"

  // 返金時刻の記録だけ、今の決まりのまま動かす。
  action recordsNow(op: int, at: int): bool = recordNow(op, at)

  // O1 ① 取消しを、先に確かめた答えのまま、利用開始時刻から後でも成立させる。
  // 破れる性質：matchesGround
  action stepCancelByOldTime = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), commitCancel(op, answerOf(cancelDone, s.cancels.get(op).saw), s.now), resultNow(op), recordsNow(op, at) }
  }
  // 取消料を、確定する時刻でなく、借主が取消しの手続きを始めた時刻で決める。
  // 破れる性質：conserved
  action stepFeeByReadTime = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), commitCancel(op, answerOf(cancelDone, cancelOk), s.cancels.get(op).at), resultNow(op), recordsNow(op, at) }
  }
  // O2 ① 利用開始時刻を過ぎる前にも、利用不能の合意を受け付ける。
  // 破れる性質：matchesGround
  action stepResultBeforeStart = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), cancelNow(op), commitResult(op, answerOf(resultDone, s.cancelledAt == -1)), recordsNow(op, at) }
  }
  // O2 ② 取消済みの予約についても、利用不能の合意を受け付ける。
  // 破れる性質：matchesGround
  action stepResultAfterCancel = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), cancelNow(op), commitResult(op, answerOf(resultDone, s.now > START)), recordsNow(op, at) }
  }
  // O2 ③ 利用不能の合意を受け付けるかを、先に確かめた答えで決める。
  // 破れる性質：decidedOnce と noWrongRefusal
  action stepResultByOldView = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), cancelNow(op), commitResult(op, if (s.results.get(op).saw) YES else NO), recordsNow(op, at) }
  }
  // O3 ① 運営担当者でない人の記録も受ける。
  // 破れる性質：onlyOperator
  action stepRecordByOther = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), cancelNow(op), resultNow(op), otherRecord(at, if (recordOk and inTime(at)) YES else NO) }
  }
  // O3 ② 返金額が決まっていなくても、返金時刻の記録を受ける。
  // 破れる性質：returnedHasAmount
  action stepRecordUndecided = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), cancelNow(op), resultNow(op), commitRecord(op, at, answerOf(recordDone(at), s.refund.returnedAt == -1 and inTime(at))) }
  }
  // O3 ③ 返金時刻がまだ記録されていないかを、先に確かめた答えで決める。
  // 破れる性質：returnedOnce と kept
  action stepRecordByOldView = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), cancelNow(op), resultNow(op), commitRecord(op, at, if (s.records.get(op).saw and inTime(at)) YES else NO) }
  }
  // O3 ④ まだ来ていない時刻を返金時刻とする記録も受ける。
  // 破れる性質：notFuture
  action stepRecordFuture = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), cancelNow(op), resultNow(op), commitRecord(op, at, answerOf(recordDone(at), recordOk and s.refund.decidedAt <= at)) }
  }
  // O3 ⑤ 返金決定時刻より前の時刻を返金時刻とする記録も受ける。
  // 破れる性質：notBeforeDecided
  action stepRecordBeforeDecided = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), cancelNow(op), resultNow(op), commitRecord(op, at, answerOf(recordDone(at), recordOk and at <= s.now)) }
  }
  // O1 ① もう取消済みの予約の取消しも、もう一度成立させる。
  // 破れる性質：decidedOnce と kept
  action stepCancelTwice = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), commitCancel(op, if (s.now < START) YES else NO, s.now), resultNow(op), recordsNow(op, at) }
  }
  // A3 もう取消済みの予約の取消しを断る。
  // 破れる性質：noWrongRepeat
  action stepRefuseSecondCancel = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), commitCancel(op, if (cancelOk) YES else NO, s.now), resultNow(op), recordsNow(op, at) }
  }
  // A3 もう受け付けた利用不能の合意を断る。
  // 破れる性質：noWrongRepeat
  action stepRefuseSecondResult = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), cancelNow(op), commitResult(op, if (resultOk) YES else NO), recordsNow(op, at) }
  }
  // A3 同じ返金時刻の記録を断る。
  // 破れる性質：noWrongRepeat
  action stepRefuseSameRecord = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), cancelNow(op), resultNow(op), commitRecord(op, at, if (recordOk and inTime(at)) YES else NO) }
  }
  // A3 違う返金時刻の記録にも、もう記録されていると答える。
  // 破れる性質：noWrongRepeat
  action stepAnswerAnyRecord = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), cancelNow(op), resultNow(op), commitRecord(op, at, answerOf(s.refund.returnedAt != -1, recordOk and inTime(at))) }
  }
}
