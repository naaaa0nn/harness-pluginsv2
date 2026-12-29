// 取消しと使えなかった結果の前後から、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module refund_once_before {
  import refund_once.* from "./取消しと使えなかった結果の前後"

  // 返金時刻の記録だけ、今の決まりのまま動かす。
  action recordsNow(op: int, at: int): bool = recordNow(op, at)

  // 予約の業務知識「予約の取消し」：プロダクトが取消しを確定する時刻が、利用開始時刻より前である
  // 取消しを、先に確かめた答えのまま、利用開始時刻から後でも成立させる。
  // 破れる性質：cancelledBeforeStart
  action stepCancelByOldTime = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), commitCancel(op, answerOf(cancelDone, s.cancels.get(op).saw), s.now), resultNow(op), recordsNow(op, at) }
  }
  // 返金の業務知識「取消時刻と返金額」：取消済みの予約の返金額は、プロダクトが取消しを確定した時刻、つまり取消時刻で決まる。
  // 取消料を、確定する時刻でなく、借主が取消しの手続きを始めた時刻で決める。
  // 破れる性質：conserved
  action stepFeeByReadTime = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), commitCancel(op, answerOf(cancelDone, cancelOk), s.cancels.get(op).at), resultNow(op), recordsNow(op, at) }
  }
  // 利用不能の予約の業務連携「利用不能の受付」：利用不能の受付を確定する時刻が、予約の利用開始時刻より後である
  // 利用開始時刻を過ぎる前にも、利用不能の合意を受け付ける。
  // 破れる性質：acceptedAfterStart
  action stepResultBeforeStart = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), commitResult(op, answerOf(resultDone, s.cancelledAt == -1)), recordsNow(op, at) }
  }
  // 利用不能の予約の業務連携「利用不能の受付」：予約が取消済みではない
  // 取消済みの予約についても、利用不能の合意を受け付ける。
  // 破れる性質：matchesGround
  action stepResultAfterCancel = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), commitResult(op, answerOf(resultDone, s.now > START)), recordsNow(op, at) }
  }
  // 返金の永続化「操作の競合」：先に受け付けた利用不能の合意による返金を一つだけ残し、後の受付には、もう受け付けていると答える
  // 利用不能の合意を受け付けるかを、先に確かめた答えで決める。
  // 破れる性質：decidedOnce と noWrongRefusal
  action stepResultByOldView = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), commitResult(op, if (s.results.get(op).saw) YES else NO), recordsNow(op, at) }
  }
  // 返金の業務知識「返金の記録」：記録する人が、運営担当者である
  // 運営担当者でない人の記録も受ける。
  // 破れる性質：onlyOperator
  action stepRecordByOther = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), resultNow(op), otherRecord(at, if (recordOk and inTime(at)) YES else NO) }
  }
  // 返金の業務知識「返金の記録」：記録する予約の、返金額が決まっている
  // 返金額が決まっていなくても、返金時刻の記録を受ける。
  // 破れる性質：returnedHasAmount
  action stepRecordUndecided = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), resultNow(op), commitRecord(op, at, answerOf(recordDone(at), s.refund.returnedAt == -1 and inTime(at))) }
  }
  // 返金の永続化「操作の競合」：先に残した返金時刻を残す。別の返金時刻の記録は断り、同じ返金時刻の記録には、もう記録されていると答える
  // 返金時刻がまだ記録されていないかを、先に確かめた答えで決める。
  // 破れる性質：returnedOnce と kept
  action stepRecordByOldView = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), resultNow(op), commitRecord(op, at, if (s.records.get(op).saw and inTime(at)) YES else NO) }
  }
  // 返金の業務知識「返金の記録」：返金時刻が、まだ来ていない時刻ではない
  // まだ来ていない時刻を返金時刻とする記録も受ける。
  // 破れる性質：notFuture
  action stepRecordFuture = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), resultNow(op), commitRecord(op, at, answerOf(recordDone(at), recordOk and s.refund.decidedAt <= zoneOf(at))) }
  }
  // 返金の業務知識「返金の記録」：返金時刻が、返金決定時刻より前ではない
  // 返金決定時刻より前の時刻を返金時刻とする記録も受ける。
  // 破れる性質：notBeforeDecided
  action stepRecordBeforeDecided = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), resultNow(op), commitRecord(op, at, answerOf(recordDone(at), recordOk and zoneOf(at) <= s.now)) }
  }
  // 予約の永続化「保存の保証」：予約が、まだ取消済みではない。
  // もう取消済みの予約の取消しも、もう一度成立させる。
  // 破れる性質：decidedOnce と kept
  action stepCancelTwice = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), commitCancel(op, if (s.now < START) YES else NO, s.now), resultNow(op), recordsNow(op, at) }
  }
  // 予約の業務知識「予約の取消し」：取り消す人が、その予約の借主である
  // 借主でない人の取消しも成立させる。
  // 破れる性質：noWrongAccept
  action stepCancelByOther = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), otherCancel(answerOf(cancelDone, cancelOk)), resultNow(op), recordsNow(op, at) }
  }
  // 予約の永続化「保存の保証」：依頼してよい人でなければ、同じ依頼でも断る。
  // 借主かを確かめる前に、もう取り消されていると答える。
  // 破れる性質：noWrongRepeat
  action stepAnswerOtherCancel = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), otherCancel(if (cancelDone) ALREADY else NO), resultNow(op), recordsNow(op, at) }
  }
  // 予約の業務知識「予約の取消し」：借主が取消済みの自分の予約をもう一度取り消そうとしたら、プロダクトは断らずに、もう取り消されていると答える
  // もう取消済みの予約の取消しを断る。
  // 破れる性質：noWrongRepeat
  action stepRefuseSecondCancel = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), commitCancel(op, if (cancelOk) YES else NO, s.now), resultNow(op), recordsNow(op, at) }
  }
  // 利用不能の予約の業務連携「利用不能の受付」：同じ予約について利用不能の合意をもう受け付けていれば、断らずに、もう受け付けていると答える
  // もう受け付けた利用不能の合意を断る。
  // 破れる性質：noWrongRepeat
  action stepRefuseSecondResult = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), commitResult(op, if (resultOk) YES else NO), recordsNow(op, at) }
  }
  // 返金の業務知識「返金の記録」：同じ返金時刻がもう記録されていれば、断らずに、もう記録されていると答える
  // 同じ返金時刻の記録を断る。
  // 破れる性質：noWrongRepeat
  action stepRefuseSameRecord = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), resultNow(op), commitRecord(op, at, if (recordOk and inTime(at)) YES else NO) }
  }
  // 返金の業務知識「返金の記録」：別の返金時刻が、もう記録されていない
  // 違う返金時刻の記録にも、もう記録されていると答える。
  // 破れる性質：noWrongRepeat
  action stepAnswerAnyRecord = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), resultNow(op), commitRecord(op, at, answerOf(s.refund.returnedAt != -1, recordOk and inTime(at))) }
  }
}
