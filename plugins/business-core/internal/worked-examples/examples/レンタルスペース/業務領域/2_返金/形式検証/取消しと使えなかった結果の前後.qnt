// 取消し、利用開始時刻、利用終了時刻、利用不能の受付、返金時刻の記録がどう前後しても、返金が一つに決まり、返金時刻の記録も一つだけ残るかを調べる。
// 検証する資料：返金の抽象モデル。注釈の I、A、O、P は、その資料の記号である。
// 予約一件を扱う。利用料は2とする。取消料の50%は1になる。
module refund_once {
  pure val FEE = 2
  pure val OPERATORS = Set(1, 2)      // 二人の運営担当者。利用不能の受付も、返金時刻の記録も、二人が重ねて行う
  // 時刻は五つに分ける。
  pure val SEVEN_DAYS = 0             // 利用開始時刻の7日前まで（ちょうどを含む）
  pure val WITHIN_SEVEN = 1           // 7日前を過ぎてから、利用開始時刻より前
  pure val START = 2                  // 利用開始時刻ちょうど
  pure val DURING = 3                 // 利用開始時刻より後、利用終了時刻より前
  pure val END = 4                    // 利用終了時刻か、その後

  // 依頼。at は先に確かめた時刻、saw は先に確かめた時に事前条件がそろっていたか。確定したら消す。
  type Req = { state: str, at: int, saw: bool }
  type Refund = { amount: int, decidedAt: int, returnedAt: int }   // -1 は、まだ無い
  type State = {
    now: int, cancelledAt: int, acceptedAt: int, refund: Refund,
    cancels: int -> Req, results: int -> Req, records: int -> Req,
    // ここから下は検査用である。
    decided: int, returned: int,      // 返金額を決めた回数、返金時刻を記録した回数
    rewritten: bool,                  // 一度残した返金の値を書き換えたか
    byOther: bool,                    // 運営担当者でない人の記録を受けたか
    refusedWrongly: bool,             // 事前条件がそろっているのに断ったか
    acceptedWrongly: bool,            // 事前条件が欠けているのに受けたか
    repeatWrongly: bool,              // 「もうそうなっている」と答えるべき時に答えないか、違う時に答えたか
  }
  var s: State

  pure val SENDS = Set(1, 2)          // 借主が送る、同じ取消しの一度目と二度目
  // 答え。ALREADY は「もうそうなっている」で、何も変えない（A3）。
  pure val YES = "yes"
  pure val NO = "no"
  pure val ALREADY = "already"

  pure val WAITING = { state: "new", at: 0, saw: false }
  pure val FINISHED = { state: "done", at: 0, saw: false }
  pure val NO_REFUND = { amount: -1, decidedAt: -1, returnedAt: -1 }

  // 導く値
  pure def cancelFee(at: int): int = if (at <= SEVEN_DAYS) 0 else FEE / 2
  def sale: int = if (s.acceptedAt != -1) 0 else if (s.cancelledAt != -1) cancelFee(s.cancelledAt)
    else if (s.now >= END) FEE else 0
  def ended: bool = s.acceptedAt != -1 or s.cancelledAt != -1 or s.now >= END

  // A3 依頼した人が求めた結果が、もう成り立っているか。
  def cancelDone: bool = s.cancelledAt != -1
  def resultDone: bool = s.acceptedAt != -1
  def recordDone(at: int): bool = s.refund.returnedAt != -1 and s.refund.returnedAt == at

  // 今の決まりでの答え
  pure def answerOf(done: bool, ok: bool): str = if (done) ALREADY else if (ok) YES else NO

  // 確定する時点の事前条件
  def cancelOk: bool = s.now < START and s.cancelledAt == -1                              // O1 ①
  def resultOk: bool = s.now > START and s.cancelledAt == -1 and s.acceptedAt == -1       // O2 ①②③
  def recordOk: bool = s.refund.amount != -1 and s.refund.returnedAt == -1                // O3 ②③
  def inTime(at: int): bool = s.refund.decidedAt <= at and at <= s.now                     // O3 ④⑤

  action init = s' = {
    now: SEVEN_DAYS, cancelledAt: -1, acceptedAt: -1, refund: NO_REFUND,
    cancels: SENDS.mapBy(_ => WAITING), results: OPERATORS.mapBy(_ => WAITING), records: OPERATORS.mapBy(_ => WAITING),
    decided: 0, returned: 0, rewritten: false, byOther: false, refusedWrongly: false, acceptedWrongly: false, repeatWrongly: false,
  }
  action advance = all { s.now < END, s' = s.with("now", s.now + 1) }
  action stutter = s' = s

  // 判断と記録を一歩で行う（P1）。
  pure def judged(t: State, ok: bool, done: bool, answer: str): State =
    t.with("refusedWrongly", t.refusedWrongly or (ok and answer != YES))
     .with("acceptedWrongly", t.acceptedWrongly or (answer == YES and not(ok)))
     .with("repeatWrongly", t.repeatWrongly or (done != (answer == ALREADY)))
  // 取消しか利用不能の受付と一緒に、返金額を決める（P2）。
  pure def decide(t: State, amount: int): State =
    val fresh = { amount: amount, decidedAt: t.now, returnedAt: -1 }
    t.with("refund", fresh).with("decided", t.decided + 1)
     .with("rewritten", t.rewritten or (t.refund != NO_REFUND and t.refund != fresh))
  pure def record(t: State, at: int): State =
    t.with("refund", t.refund.with("returnedAt", at)).with("returned", t.returned + 1)
     .with("rewritten", t.rewritten or (t.refund.returnedAt != -1 and t.refund.returnedAt != at))

  // O1 予約の取消し。feeAt は、取消料に使う時刻である。
  action readCancel(n: int): bool = all { s.cancels.get(n).state == "new",
    s' = s.with("cancels", s.cancels.set(n, { state: "read", at: s.now, saw: cancelOk })) }
  action commitCancel(n: int, answer: str, feeAt: int): bool = all { s.cancels.get(n).state == "read",
    val t = judged(s, cancelOk, cancelDone, answer).with("cancels", s.cancels.set(n, FINISHED))
    s' = if (answer == YES) decide(t, FEE - cancelFee(feeAt)).with("cancelledAt", s.now) else t }
  // O2 利用不能の受付
  action readResult(op: int): bool = all { s.results.get(op).state == "new",
    s' = s.with("results", s.results.set(op, { state: "read", at: 0, saw: resultOk })) }
  action commitResult(op: int, answer: str): bool = all { s.results.get(op).state == "read",
    val t = judged(s, resultOk, resultDone, answer).with("results", s.results.set(op, FINISHED))
    s' = if (answer == YES) decide(t, FEE).with("acceptedAt", s.now) else t }
  // O3 返金時刻の記録。at は、運営担当者が伝えた返金時刻である。
  action readRecord(op: int): bool = all { s.records.get(op).state == "new",
    s' = s.with("records", s.records.set(op, { state: "read", at: 0, saw: recordOk })) }
  action commitRecord(op: int, at: int, answer: str): bool = all { s.records.get(op).state == "read",
    val t = judged(s, recordOk and inTime(at), recordDone(at), answer).with("records", s.records.set(op, FINISHED))
    s' = if (answer == YES) record(t, at) else t }
  // 運営担当者でない人が、返金時刻を記録しようとする。
  action otherRecord(at: int, answer: str): bool =
    val t = judged(s, false, false, answer)
    s' = if (answer == YES) record(t, at).with("byOther", true) else t

  action reads(op: int): bool = any { advance, readCancel(op), readResult(op), readRecord(op), stutter }
  // 今の決まり
  action cancelNow(n: int): bool = commitCancel(n, answerOf(cancelDone, cancelOk), s.now)
  action resultNow(op: int): bool = commitResult(op, answerOf(resultDone, resultOk))
  action recordBy(op: int, at: int): bool = commitRecord(op, at, answerOf(recordDone(at), recordOk and inTime(at)))
  action recordNow(op: int, at: int): bool = any { recordBy(op, at), otherRecord(at, NO) }
  action step = {
    nondet op = OPERATORS.oneOf()
    nondet at = 0.to(END).oneOf()
    any { reads(op), cancelNow(op), resultNow(op), recordNow(op, at) }
  }

  // I1 終わった予約では、返金額と、貸主の売上になる額を足すと利用料になる。
  val conserved = ended implies (if (s.refund.amount == -1) 0 else s.refund.amount) + sale == FEE
  // I2 返金額が決まるのは、多くても一回である。
  val decidedOnce = s.decided <= 1
  // I3 返金時刻の記録は、多くても一つである。
  val returnedOnce = s.returned <= 1
  // I4 返金があるのは、取消しか利用不能の合意の一方だけがあるときで、返金額も返金決定時刻もそこから決まる。
  val matchesGround = and {
    not(s.cancelledAt != -1 and s.acceptedAt != -1),
    (s.refund.amount != -1) iff (s.cancelledAt != -1 or s.acceptedAt != -1),
    s.cancelledAt != -1 implies s.refund.amount == FEE - cancelFee(s.cancelledAt) and s.refund.decidedAt == s.cancelledAt,
    s.acceptedAt != -1 implies s.refund.amount == FEE and s.refund.decidedAt == s.acceptedAt,
  }
  // I5 返金時刻の記録がある予約には、返金額がある。
  val returnedHasAmount = s.refund.returnedAt != -1 implies s.refund.amount != -1
  // I6 返金時刻は、今より後にならない。
  val notFuture = s.refund.returnedAt <= s.now
  // I7 返金時刻を記録したのは、運営担当者である。
  val onlyOperator = not(s.byOther)
  // I8 一度残した返金額と時刻は、書き換わらない。
  val kept = not(s.rewritten)
  // I9 返金時刻は、返金決定時刻より前にならない。
  val notBeforeDecided = (s.refund.returnedAt != -1 and s.refund.amount != -1) implies s.refund.decidedAt <= s.refund.returnedAt
  // A1 事前条件がそろえば断らない。
  val noWrongRefusal = not(s.refusedWrongly)
  // A2 事前条件が欠ければ受けない。
  val noWrongAccept = not(s.acceptedWrongly)

  // A3 依頼した人が求めた結果がもう成り立っている時に、そしてその時だけ、もうそうなっていると答える。
  val noWrongRepeat = not(s.repeatWrongly)

  run cancelTest = init.then(advance).then(readCancel(1)).then(cancelNow(1)).expect(s.refund.amount == 1 and conserved)
  run unusableTest = init.then(3.reps(_ => advance)).then(readResult(1)).then(resultNow(1)).expect(s.refund.amount == 2)
  run usedTest = init.then(4.reps(_ => advance)).expect(s.refund == NO_REFUND and sale == 2)
  run lateRecordTest = init.then(readCancel(1)).then(cancelNow(1)).then(2.reps(_ => advance)).then(readRecord(1))
    .then(recordBy(1, 1)).expect(s.refund.returnedAt == 1 and s.now == 2)
  run cancelAtStartTest = init.then(advance).then(readCancel(1)).expect(s.cancels.get(1).saw).then(advance).then(cancelNow(1))
    .expect(s.refund == NO_REFUND and s.cancelledAt == -1)
  run resultAtStartTest = init.then(2.reps(_ => advance)).then(readResult(1)).then(resultNow(1)).expect(s.refund == NO_REFUND)
  run crossSevenDaysTest = init.then(readCancel(1)).then(advance).then(cancelNow(1)).expect(s.refund.amount == 1)
  run twoResultsTest = init.then(3.reps(_ => advance)).then(readResult(1)).then(readResult(2))
    .expect(s.results.get(1).saw and s.results.get(2).saw).then(resultNow(1)).then(advance).then(resultNow(2))
    .expect(s.decided == 1 and s.refund.decidedAt == DURING)
  run twoRecordsTest = init.then(readCancel(1)).then(cancelNow(1)).then(readRecord(1)).then(readRecord(2))
    .expect(s.records.get(1).saw and s.records.get(2).saw).then(recordBy(1, 0)).then(advance)
    .then(recordBy(2, 1)).expect(s.returned == 1 and s.refund.returnedAt == 0)
  // 利用開始時刻より前に取り消し、利用開始時刻より後に同じ取消しがもう一度届く。何も変わらない。
  run cancelAgainTest = init.then(readCancel(1)).then(cancelNow(1)).then(2.reps(_ => advance)).then(readCancel(2)).then(cancelNow(2))
    .expect(s.decided == 1 and s.cancelledAt == 0 and s.refund.amount == 2 and noWrongRepeat)
  // 同じ返金時刻の記録が、もう一度届く。
  run sameRecordTest = init.then(readCancel(1)).then(cancelNow(1)).then(readRecord(1)).then(recordBy(1, 0)).then(advance)
    .then(readRecord(2)).then(recordBy(2, 0)).expect(s.returned == 1 and s.refund.returnedAt == 0 and noWrongRepeat)
  run futureRecordTest = init.then(readCancel(1)).then(cancelNow(1)).then(readRecord(1))
    .then(recordBy(1, 1)).expect(s.refund.returnedAt == -1)
  // 返金決定時刻より前の時刻の記録を断り、返金決定時刻と同じ時刻の記録は受ける。
  run beforeDecidedTest = init.then(advance).then(readCancel(1)).then(cancelNow(1)).then(readRecord(1)).then(readRecord(2))
    .then(recordBy(1, 0)).expect(s.refund.returnedAt == -1)
    .then(recordBy(2, 1)).expect(s.refund.returnedAt == 1)
}
