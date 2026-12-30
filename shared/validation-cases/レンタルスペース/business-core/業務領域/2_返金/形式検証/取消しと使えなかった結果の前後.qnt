// 取消し、利用開始時刻、利用終了時刻、利用不能の受付、返金時刻の記録がどう前後しても、返金が一つに決まり、返金時刻の記録も一つだけ残るかを調べる。
// 検証する資料：返金の業務知識、返金の永続化、予約の業務知識、予約の永続化、利用不能の予約の業務連携。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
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
  // 運営担当者が伝える返金時刻。一つの区分に、異なる時刻を二つ置く。二つが同じ時刻かどうかで、答えが変わるからである。
  // 同じ区分の中では、返金決定時刻より前でも、今より後でもないとみなす。
  pure def timeIn(zone: int, which: int): int = 2 * zone + which
  pure def zoneOf(at: int): int = at / 2
  pure val TIMES = 0.to(timeIn(END, 1))

  // 依頼。at は先に確かめた時刻、saw は先に確かめた時に条件がそろっていたか。確定したら消す。
  type Req = { state: str, at: int, saw: bool }
  type Refund = { amount: int, decidedAt: int, returnedAt: int }   // -1 は、まだ無い
  type State = {
    now: int, cancelledAt: int, acceptedAt: int, refund: Refund,
    cancels: int -> Req, results: int -> Req, records: int -> Req,
    // ここから下は検査用である。
    decided: int, returned: int,      // 返金額を決めた回数、返金時刻を記録した回数
    rewritten: bool,                  // 一度残した返金の値を書き換えたか
    byOther: bool,                    // 運営担当者でない人の記録を受けたか
    refusedWrongly: bool,             // 条件がそろっているのに断ったか
    acceptedWrongly: bool,            // 条件が欠けているのに受けたか
    repeatWrongly: bool,              // 「もうそうなっている」と答えるべき時に答えないか、違う時に答えたか
  }
  var s: State

  pure val SENDS = Set(1, 2)          // 借主が送る、同じ取消しの一度目と二度目
  // 答え。ALREADY は「もうそうなっている」で、何も変えない。
  pure val YES = "yes"
  pure val NO = "no"
  pure val ALREADY = "already"

  pure val WAITING = { state: "new", at: 0, saw: false }
  pure val FINISHED = { state: "done", at: 0, saw: false }
  pure val NO_REFUND = { amount: -1, decidedAt: -1, returnedAt: -1 }

  // ---- 状態から求める値 ----
  // 返金の業務知識「取消時刻と返金額」：利用開始時刻の、ちょうど7日前まで（ちょうどを含む）
  // 返金の業務知識「取消時刻と返金額」：利用開始時刻のちょうど7日前を過ぎてから、利用開始時刻より前
  pure def cancelFee(at: int): int = if (at <= SEVEN_DAYS) 0 else FEE / 2
  // 貸主への支払いの業務知識「売上」：取消済みの予約では、借主に返さなかった取消料だけが売上になる。
  // 貸主への支払いの業務知識「売上」：利用不能の予約では、借主に利用料の全額を返すので、売上は0円になる。
  // 返金の業務知識「返金」：利用済みの予約には、返金は無い。
  def sale: int = if (s.acceptedAt != -1) 0 else if (s.cancelledAt != -1) cancelFee(s.cancelledAt)
    else if (s.now >= END) FEE else 0
  def ended: bool = s.acceptedAt != -1 or s.cancelledAt != -1 or s.now >= END

  // 予約の業務知識「予約の取消し」：借主が取消済みの自分の予約をもう一度取り消そうとしたら、プロダクトは断らずに、もう取り消されていると答える
  // 依頼した人が求めた結果が、もう成り立っているか。
  def cancelDone: bool = s.cancelledAt != -1
  // 利用不能の予約の業務連携「利用不能の受付」：同じ予約について利用不能の合意をもう受け付けていれば、断らずに、もう受け付けていると答える
  def resultDone: bool = s.acceptedAt != -1
  // 返金の業務知識「返金の記録」：同じ返金時刻がもう記録されていれば、断らずに、もう記録されていると答える
  def recordDone(at: int): bool = s.refund.returnedAt != -1 and s.refund.returnedAt == at

  // 今の決まりでの答え
  pure def answerOf(done: bool, ok: bool): str = if (done) ALREADY else if (ok) YES else NO

  // ---- 確定する時点で確かめる条件 ----
  // 予約の業務知識「予約の取消し」：プロダクトが取消しを確定する時刻が、利用開始時刻より前である
  // 予約の永続化「保存の保証」：予約が、まだ取消済みではない。
  def cancelOk: bool = s.now < START and s.cancelledAt == -1
  // 利用不能の予約の業務連携「利用不能の受付」：利用不能の受付を確定する時刻が、予約の利用開始時刻より後である
  // 利用不能の予約の業務連携「利用不能の受付」：予約が取消済みではない
  // 返金の永続化「保存の保証」：同じ予約の利用不能の合意を、まだ受け付けていない。
  def resultOk: bool = s.now > START and s.cancelledAt == -1 and s.acceptedAt == -1
  // 返金の業務知識「返金の記録」：記録する予約の、返金額が決まっている
  // 返金の業務知識「返金の記録」：別の返金時刻が、もう記録されていない
  def recordOk: bool = s.refund.amount != -1 and s.refund.returnedAt == -1
  // 返金の業務知識「返金の記録」：返金時刻が、まだ来ていない時刻ではない
  // 返金の業務知識「返金の記録」：返金時刻が、返金決定時刻より前ではない
  def inTime(at: int): bool = s.refund.decidedAt <= zoneOf(at) and zoneOf(at) <= s.now

  // ---- 検査に使う答え。上の式を使わず、業務の文から別に書く ----
  // 予約の業務知識「予約の取消し」：プロダクトは、次の二つを満たせば、予約を取消済みにする。
  pure def expectedCancel(t: State): str = if (t.cancelledAt >= 0) ALREADY
    else if (Set(SEVEN_DAYS, WITHIN_SEVEN).contains(t.now)) YES else NO
  // 利用不能の予約の業務連携「利用不能の受付」：プロダクトは、次の二つを満たせば、利用不能の合意を受け付ける。
  pure def expectedResult(t: State): str = if (t.acceptedAt >= 0) ALREADY
    else if (t.cancelledAt < 0 and Set(DURING, END).contains(t.now)) YES else NO
  // 返金の業務知識「返金の記録」：プロダクトは、次の五つを満たせば、返金時刻を残す。
  pure def expectedRecord(t: State, at: int): str = if (t.refund.returnedAt >= 0) (if (at == t.refund.returnedAt) ALREADY else NO)
    else if (t.refund.amount >= 0 and timeIn(t.refund.decidedAt, 0) <= at and at <= timeIn(t.now, 1)) YES else NO

  action init = s' = {
    now: SEVEN_DAYS, cancelledAt: -1, acceptedAt: -1, refund: NO_REFUND,
    cancels: SENDS.mapBy(_ => WAITING), results: OPERATORS.mapBy(_ => WAITING), records: OPERATORS.mapBy(_ => WAITING),
    decided: 0, returned: 0, rewritten: false, byOther: false, refusedWrongly: false, acceptedWrongly: false, repeatWrongly: false,
  }
  action advance = all { s.now < END, s' = s.with("now", s.now + 1) }
  action stutter = s' = s

  // 返金の永続化「操作の競合」：どの場合も、プロダクトは操作を一つずつ順に確定し、後の操作は、先に確定したものを確かめてから答える。
  // 確かめ直すことと残すことを一歩で行い、間に別の操作を入れない。
  pure def judged(t: State, expected: str, answer: str): State =
    t.with("refusedWrongly", t.refusedWrongly or (expected == YES and answer != YES))
     .with("acceptedWrongly", t.acceptedWrongly or (answer == YES and expected != YES))
     .with("repeatWrongly", t.repeatWrongly or ((expected == ALREADY) != (answer == ALREADY)))
  // 返金の業務知識「返金額の決定」：返金額は、運営担当者が一件ずつ判断するのではなく、次のどちらかが起きた時に決まる。
  // 返金の永続化「記録する事実と時点」：利用不能の合意を受け付けることと、返金額を利用料の全額に決めることは、いつも一緒に起きる
  // 取消しか利用不能の受付と、返金額の決定を、一歩で残す。
  pure def decide(t: State, amount: int): State =
    val fresh = { amount: amount, decidedAt: t.now, returnedAt: -1 }
    t.with("refund", fresh).with("decided", t.decided + 1)
     .with("rewritten", t.rewritten or (t.refund != NO_REFUND and t.refund != fresh))
  // 返金の永続化「保存の保証」：返金の理由、返金額、返金決定時刻は変えない。
  pure def record(t: State, at: int): State =
    t.with("refund", t.refund.with("returnedAt", at)).with("returned", t.returned + 1)
     .with("rewritten", t.rewritten or (t.refund.returnedAt != -1 and t.refund.returnedAt != at))

  // 予約の取消し。feeAt は、取消料に使う時刻である。
  action readCancel(n: int): bool = all { s.cancels.get(n).state == "new",
    s' = s.with("cancels", s.cancels.set(n, { state: "read", at: s.now, saw: cancelOk })) }
  // 返金の業務知識「取消時刻と返金額」：取消済みの予約の返金額は、プロダクトが取消しを確定した時刻、つまり取消時刻で決まる。
  action commitCancel(n: int, answer: str, feeAt: int): bool = all { s.cancels.get(n).state == "read",
    val t = judged(s, expectedCancel(s), answer).with("cancels", s.cancels.set(n, FINISHED))
    s' = if (answer == YES) decide(t, FEE - cancelFee(feeAt)).with("cancelledAt", s.now) else t }
  // 予約の業務知識「予約の取消し」：取り消す人が、その予約の借主である
  // 予約の永続化「保存の保証」：依頼してよい人でなければ、同じ依頼でも断る。
  // 借主でない人が、予約を取り消そうとする。もう取り消されていても、答えは「断る」である。
  action otherCancel(answer: str): bool =
    val t = judged(s, NO, answer)
    s' = if (answer == YES) decide(t, FEE - cancelFee(s.now)).with("cancelledAt", s.now) else t
  // 利用不能の受付
  action readResult(op: int): bool = all { s.results.get(op).state == "new",
    s' = s.with("results", s.results.set(op, { state: "read", at: 0, saw: resultOk })) }
  // 返金の業務知識「返金額の決定」：プロダクトが、利用不能の合意を受け付けた
  action commitResult(op: int, answer: str): bool = all { s.results.get(op).state == "read",
    val t = judged(s, expectedResult(s), answer).with("results", s.results.set(op, FINISHED))
    s' = if (answer == YES) decide(t, FEE).with("acceptedAt", s.now) else t }
  // 返金時刻の記録。at は、運営担当者が伝えた返金時刻である。
  action readRecord(op: int): bool = all { s.records.get(op).state == "new",
    s' = s.with("records", s.records.set(op, { state: "read", at: 0, saw: recordOk })) }
  action commitRecord(op: int, at: int, answer: str): bool = all { s.records.get(op).state == "read",
    val t = judged(s, expectedRecord(s, at), answer).with("records", s.records.set(op, FINISHED))
    s' = if (answer == YES) record(t, at) else t }
  // 返金の業務知識「返金の記録」：記録する人が、運営担当者である
  // 運営担当者でない人が、返金時刻を記録しようとする。
  action otherRecord(at: int, answer: str): bool =
    val t = judged(s, NO, answer)
    s' = if (answer == YES) record(t, at).with("byOther", true) else t

  action reads(op: int): bool = any { advance, otherCancel(NO), readCancel(op), readResult(op), readRecord(op), stutter }
  // 今の決まり
  action cancelNow(n: int): bool = commitCancel(n, answerOf(cancelDone, cancelOk), s.now)
  action resultNow(op: int): bool = commitResult(op, answerOf(resultDone, resultOk))
  action recordBy(op: int, at: int): bool = commitRecord(op, at, answerOf(recordDone(at), recordOk and inTime(at)))
  action recordNow(op: int, at: int): bool = any { recordBy(op, at), otherRecord(at, NO) }
  action step = {
    nondet op = OPERATORS.oneOf()
    nondet at = TIMES.oneOf()
    any { reads(op), cancelNow(op), resultNow(op), recordNow(op, at) }
  }

  // 返金の業務知識「常に成り立つ条件」：終わった予約では、返金額と、貸主の売上になる額を足すと、利用料になる。
  val conserved = ended implies (if (s.refund.amount == -1) 0 else s.refund.amount) + sale == FEE
  // 返金の業務知識「常に成り立つ条件」：一件の予約の返金は、多くても一回である。
  // 返金額が決まる回数を数える。
  val decidedOnce = s.decided <= 1
  // 返金の業務知識「常に成り立つ条件」：一件の予約の返金は、多くても一回である。
  // 返金の業務知識「返金の記録」：別の返金時刻が、もう記録されていない
  // 返金時刻を記録する回数を数える。
  val returnedOnce = s.returned <= 1
  // 返金の業務知識「返金額の決定」：返金額は、運営担当者が一件ずつ判断するのではなく、次のどちらかが起きた時に決まる。
  // 返金の業務知識「取消時刻と返金額」：取消済みの予約の返金額は、プロダクトが取消しを確定した時刻、つまり取消時刻で決まる。
  // 返金の業務知識「概念とその関係」：一件の予約で取消しと利用不能の受付がともに成立することはないため、返金は多くても一回である。
  // 返金の永続化「論理テーブル」：返金決定時刻。取消時刻か、利用不能の受付時刻と同じ
  val matchesGround = and {
    not(s.cancelledAt != -1 and s.acceptedAt != -1),
    (s.refund.amount != -1) iff (s.cancelledAt != -1 or s.acceptedAt != -1),
    s.cancelledAt != -1 implies s.refund.amount == (if (s.cancelledAt == SEVEN_DAYS) 2 else 1) and s.refund.decidedAt == s.cancelledAt,
    s.acceptedAt != -1 implies s.refund.amount == FEE and s.refund.decidedAt == s.acceptedAt,
  }
  // 予約の業務知識「予約の取消し」：プロダクトが取消しを確定する時刻が、利用開始時刻より前である
  val cancelledBeforeStart = s.cancelledAt < START
  // 利用不能の予約の業務連携「利用不能の受付」：利用不能の受付を確定する時刻が、予約の利用開始時刻より後である
  val acceptedAfterStart = s.acceptedAt == -1 or s.acceptedAt > START
  // 返金の業務知識「返金の記録」：記録する予約の、返金額が決まっている
  val returnedHasAmount = s.refund.returnedAt != -1 implies s.refund.amount != -1
  // 返金の業務知識「返金の記録」：返金時刻が、まだ来ていない時刻ではない
  val notFuture = s.refund.returnedAt <= timeIn(s.now, 1)
  // 返金の業務知識「返金の記録」：記録する人が、運営担当者である
  val onlyOperator = not(s.byOther)
  // 返金の業務知識「返金の状態」：返金額と返金決定日は、最初に決まった値を保つ。
  // 返金の業務知識「返金の記録」：記録した返金時刻は、取り消すことも直すこともできない。
  val kept = not(s.rewritten)
  // 返金の業務知識「返金の記録」：返金時刻が、返金決定時刻より前ではない
  val notBeforeDecided = (s.refund.returnedAt != -1 and s.refund.amount != -1) implies timeIn(s.refund.decidedAt, 0) <= s.refund.returnedAt
  // 予約の業務知識「予約の取消し」：プロダクトは、次の二つを満たせば、予約を取消済みにする。
  // 利用不能の予約の業務連携「利用不能の受付」：プロダクトは、次の二つを満たせば、利用不能の合意を受け付ける。
  // 返金の業務知識「返金の記録」：プロダクトは、次の五つを満たせば、返金時刻を残す。
  // 条件がそろえば断らない。
  val noWrongRefusal = not(s.refusedWrongly)
  // 返金の業務知識「返金額の決定」：プロダクトが予約の取消しを断ったときと、利用不能の受付を断ったときは、返金額も決まらない。
  // 返金の業務知識「返金の記録」：プロダクトが記録を断ったとき、前に残した返金時刻は変わらない。
  // 条件が一つでも欠ければ受けない。
  val noWrongAccept = not(s.acceptedWrongly)

  // 予約の永続化「保存の保証」：依頼した人が求めた結果がもう成り立っていれば、「もうそうなっている」と答え、前に残した記録と時刻は変えない。
  // 予約の永続化「保存の保証」：依頼の中身が違えば、同じ依頼とみなさない。
  // 依頼した人が求めた結果がもう成り立っている時に、そしてその時だけ、もうそうなっていると答える。
  val noWrongRepeat = not(s.repeatWrongly)

  run cancelTest = init.then(advance).then(readCancel(1)).then(cancelNow(1)).expect(s.refund.amount == 1 and conserved)
  run unusableTest = init.then(3.reps(_ => advance)).then(readResult(1)).then(resultNow(1)).expect(s.refund.amount == 2)
  run usedTest = init.then(4.reps(_ => advance)).expect(s.refund == NO_REFUND and sale == 2)
  run lateRecordTest = init.then(readCancel(1)).then(cancelNow(1)).then(2.reps(_ => advance)).then(readRecord(1))
    .then(recordBy(1, timeIn(1, 0))).expect(s.refund.returnedAt == timeIn(1, 0) and s.now == 2)
  // 利用開始時刻ちょうどの取消しは、その後に何も起きなくても断る。
  run cancelAtStartTest = init.then(advance).then(readCancel(1)).expect(s.cancels.get(1).saw).then(advance).then(cancelNow(1))
    .expect(s.refund == NO_REFUND and s.cancelledAt == -1)
  run resultAtStartTest = init.then(2.reps(_ => advance)).then(readResult(1)).then(resultNow(1)).expect(s.refund == NO_REFUND)
  run crossSevenDaysTest = init.then(readCancel(1)).then(advance).then(cancelNow(1)).expect(s.refund.amount == 1)
  run twoResultsTest = init.then(3.reps(_ => advance)).then(readResult(1)).then(readResult(2))
    .expect(s.results.get(1).saw and s.results.get(2).saw).then(resultNow(1)).then(advance).then(resultNow(2))
    .expect(s.decided == 1 and s.refund.decidedAt == DURING)
  run twoRecordsTest = init.then(readCancel(1)).then(cancelNow(1)).then(readRecord(1)).then(readRecord(2))
    .expect(s.records.get(1).saw and s.records.get(2).saw).then(recordBy(1, 0)).then(advance)
    .then(recordBy(2, timeIn(1, 0))).expect(s.returned == 1 and s.refund.returnedAt == 0)
  // 返金の永続化の BDD-REFUND-011。同じ日の別の返金時刻の記録は断る。
  run otherTimeRecordTest = init.then(readCancel(1)).then(cancelNow(1)).then(readRecord(1)).then(readRecord(2))
    .then(recordBy(1, timeIn(0, 0))).then(recordBy(2, timeIn(0, 1)))
    .expect(s.returned == 1 and s.refund.returnedAt == timeIn(0, 0) and noWrongRepeat and noWrongAccept)
  // 利用開始時刻より前に取り消し、利用開始時刻より後に同じ取消しがもう一度届く。何も変わらない。
  run cancelAgainTest = init.then(readCancel(1)).then(cancelNow(1)).then(2.reps(_ => advance)).then(readCancel(2)).then(cancelNow(2))
    .expect(s.decided == 1 and s.cancelledAt == 0 and s.refund.amount == 2 and noWrongRepeat)
  // 借主が取り消す前にも後にも、借主でない人の取消しは断る。
  run otherCancelTest = init.then(otherCancel(NO)).expect(s.cancelledAt == -1).then(readCancel(1)).then(cancelNow(1)).then(otherCancel(NO))
    .expect(s.decided == 1 and noWrongRepeat and noWrongAccept and noWrongRefusal)
  // 同じ返金時刻の記録が、もう一度届く。
  run sameRecordTest = init.then(readCancel(1)).then(cancelNow(1)).then(readRecord(1)).then(recordBy(1, 0)).then(advance)
    .then(readRecord(2)).then(recordBy(2, 0)).expect(s.returned == 1 and s.refund.returnedAt == 0 and noWrongRepeat)
  run futureRecordTest = init.then(readCancel(1)).then(cancelNow(1)).then(readRecord(1))
    .then(recordBy(1, timeIn(1, 0))).expect(s.refund.returnedAt == -1)
  // 返金決定時刻より前の時刻の記録を断り、返金決定時刻と同じ時刻の記録は受ける。
  run beforeDecidedTest = init.then(advance).then(readCancel(1)).then(cancelNow(1)).then(readRecord(1)).then(readRecord(2))
    .then(recordBy(1, 0)).expect(s.refund.returnedAt == -1)
    .then(recordBy(2, timeIn(1, 0))).expect(s.refund.returnedAt == timeIn(1, 0))
}
