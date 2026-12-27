// 承認、取り下げ、期限切れ、代金の答え、打ち切り、外の予定が重なったとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「承認と期限と代金の答え.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module answer_once_before {
  pure val OPS: Set[str] = Set("approve", "withdraw", "expire", "paid", "refused", "giveUp", "overlap")
  pure val SLOTS: Set[str] = Set("x", "y")
  // ending は "" なら終わっていない。consentAt は -1 なら同意の行が無い。
  type Row = { consentAt: int, ending: str, answer: str, refund: bool, released: bool }

  var instant: bool             // すぐ成立する部屋
  var row: Row
  var now: int
  var reading: str -> { op: str, at: int }   // 読んで「できる」と判定し、まだ確定していない操作と、読んだ時刻
  var took: str                 // カード会社の側で起きたこと。"" は未定、"taken" は受け取った、"none" は受け取らなかった
  var first: str                // 最初に確定した、承認、取り下げ、期限切れのどれか
  var flipped: bool             // 一度決まった答えが、別の答えに変わった

  pure def asked(r: Row): bool = r.consentAt >= 0
  def allowed(o: str, r: Row, t: int, c: str): bool =
    if (o == "approve") r.ending == "" and not(asked(r)) and t < 1
    else if (o == "withdraw") r.ending == "" and not(asked(r)) and t < 1
    else if (o == "expire") r.ending == "" and not(asked(r)) and t >= 1
    else if (o == "giveUp") r.ending == "" and asked(r) and r.answer == "" and t >= 2
    else if (o == "overlap") instant and r.ending == "" and asked(r)
    else if (o == "paid") asked(r) and r.answer == "" and c == "taken"
    else asked(r) and r.answer == "" and c == "none"
  pure def result(o: str, r: Row, t: int): Row =
    if (o == "approve") r.with("consentAt", t)
    else if (o == "withdraw") r.with("ending", "withdrawn").with("released", true)
    else if (o == "expire") r.with("ending", "expired").with("released", true)
    else if (o == "overlap") r.with("ending", "overlapped").with("released", true)
    else if (o == "giveUp") r.with("ending", "unpaid").with("released", true)
    else if (o == "refused") {
      val q = r.with("answer", "failed")
      if (r.ending == "") q.with("ending", "unpaid").with("released", true) else q
    } else {
      val q = r.with("answer", "done")
      if (r.ending == "") q.with("ending", "agreed") else q.with("refund", true)
    }

  pure val NONE = { op: "", at: 0 }
  action start(i: bool): bool = all {
    instant' = i,
    row' = { consentAt: if (i) 0 else -1, ending: "", answer: "", refund: false, released: false },
    now' = 0, reading' = SLOTS.mapBy(_ => NONE), took' = "", first' = "", flipped' = false,
  }
  action init = { nondet i = Set(true, false).oneOf() start(i) }
  action keep = all { row' = row, first' = first, flipped' = flipped, instant' = instant }
  action read(s: str, o: str): bool = all {
    reading.get(s) == NONE, allowed(o, row, now, took),
    reading' = reading.set(s, { op: o, at: now }), keep, now' = now, took' = took,
  }
  action stop(s: str): bool = all { reading.get(s) != NONE, reading' = reading.set(s, NONE), keep, now' = now, took' = took }
  action write(s: str, ok: bool, after: Row): bool = {
    val o = reading.get(s).op
    all {
      reading.get(s) != NONE, reading' = reading.set(s, NONE), now' = now, took' = took,
      row' = if (ok) after else row,
      first' = if (ok and first == "" and Set("approve", "withdraw", "expire").contains(o)) o else first,
      instant' = instant,
      flipped' = (flipped or (ok and row.ending != "" and after.ending != row.ending)),
    }
  }
  action commit(s: str): bool = write(s, allowed(reading.get(s).op, row, now, took), result(reading.get(s).op, row, now))
  action tick = all { now < 2, now' = now + 1, reading' = reading, keep, took' = took }
  action card(c: str): bool = all { asked(row), took == "", took' = c, reading' = reading, keep, now' = now }
  action stutter = all { keep, reading' = reading, now' = now, took' = took }
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet s = SLOTS.oneOf()
    nondet o = OPS.oneOf()
    nondet c = Set("taken", "none").oneOf()
    any { read(s, o), commit(s), stop(s), tick, card(c), stutter }
  }

  val oneAnswer = not(flipped)
  val agreedHasBoth = row.ending == "agreed" implies row.consentAt == 0 and row.answer == "done"
  val moneyAccounted = row.answer == "done" implies ((row.ending == "agreed") != row.refund)
  val firstAcceptedWins = {
    and {
      first == "approve" implies row.ending != "withdrawn" and row.ending != "expired",
      first == "withdraw" implies row.ending == "withdrawn",
      first == "expire" implies row.ending == "expired",
    }
  }
  val heldWhileAlive = row.released == (row.ending != "" and row.ending != "agreed")
  // すべての期限が過ぎたのに、終わっておらず、終わらせる操作も無い、という状態が無い。
  val neverStuck = now == 2 and row.ending == "" implies allowed("expire", row, now, took) or allowed("giveUp", row, now, took)

  action others(s: str, o: str, c: str): bool = any { read(s, o), stop(s), tick, card(c), stutter }
  def nowAllowed(p: str): bool = allowed(p, row, now, took)
  // 確定する時に判定し直さない。
  action stepAsRead = {
    nondet s = SLOTS.oneOf()
    nondet o = OPS.oneOf()
    nondet c = Set("taken", "none").oneOf()
    any { others(s, o, c), write(s, true, result(reading.get(s).op, row, reading.get(s).at)) }
  }
  // 期限の前に読んでいれば、期限の後に受け付けた承認も有効とする。
  action stepLateApproval = {
    nondet s = SLOTS.oneOf()
    nondet o = OPS.oneOf()
    nondet c = Set("taken", "none").oneOf()
    any { others(s, o, c), write(s, nowAllowed(reading.get(s).op) or (reading.get(s).op == "approve" and row.ending == "" and not(asked(row))), result(reading.get(s).op, row, now)) }
  }
  // 代金の答えを待たず、承認した時に成立とする。
  action stepAgreeUnpaid = {
    nondet s = SLOTS.oneOf()
    nondet o = OPS.oneOf()
    nondet c = Set("taken", "none").oneOf()
    any { others(s, o, c), write(s, nowAllowed(reading.get(s).op), if (reading.get(s).op == "approve") result("approve", row, now).with("ending", "agreed") else result(reading.get(s).op, row, now)) }
  }
  // 承認の後でも、返事の期限が来れば時間を手放す。
  action freeAtDeadline = all { now >= 1, row.ending == "", row' = row.with("released", true), first' = first, flipped' = flipped, instant' = instant, reading' = reading, now' = now, took' = took }
  action stepFreeAtDeadline = {
    nondet s = SLOTS.oneOf()
    nondet o = OPS.oneOf()
    nondet c = Set("taken", "none").oneOf()
    any { others(s, o, c), commit(s), freeAtDeadline }
  }
  // 終わった申込みの時間を手放さない。
  action stepKeepTime = {
    nondet s = SLOTS.oneOf()
    nondet o = OPS.oneOf()
    nondet c = Set("taken", "none").oneOf()
    any { others(s, o, c), write(s, nowAllowed(reading.get(s).op), result(reading.get(s).op, row, now).with("released", false)) }
  }
  // 代金の答えを待つ期限を決めない。打ち切りが無いので、終わらせる操作は期限切れだけになる。
  val neverStuckNoLimit = now == 2 and row.ending == "" implies allowed("expire", row, now, took)
  action stepWaitForever = {
    nondet s = SLOTS.oneOf()
    nondet o = OPS.oneOf()
    nondet c = Set("taken", "none").oneOf()
    any { others(s, o, c), all { reading.get(s).op != "giveUp", commit(s) } }
  }
  // 終わった後に受け取れたと分かった代金を、返す義務として残さない。
  action stepDropLate = {
    nondet s = SLOTS.oneOf()
    nondet o = OPS.oneOf()
    nondet c = Set("taken", "none").oneOf()
    any { others(s, o, c), write(s, nowAllowed(reading.get(s).op), result(reading.get(s).op, row, now).with("refund", false)) }
  }
  // 終わった後に受け取れたと分かった代金で、成立させる。
  action stepReviveLate = {
    nondet s = SLOTS.oneOf()
    nondet o = OPS.oneOf()
    nondet c = Set("taken", "none").oneOf()
    any { others(s, o, c), write(s, nowAllowed(reading.get(s).op), if (reading.get(s).op == "paid") row.with("answer", "done").with("ending", "agreed") else result(reading.get(s).op, row, now)) }
  }
  // すぐ成立する部屋で、成立した後に重なった外の予定でも終わらせる。
  action stepOverlapEndsAgreed = {
    nondet s = SLOTS.oneOf()
    nondet o = OPS.oneOf()
    nondet c = Set("taken", "none").oneOf()
    any { others(s, o, c), write(s, nowAllowed(reading.get(s).op) or (reading.get(s).op == "overlap" and row.ending == "agreed"), result(reading.get(s).op, row, now)) }
  }
}
