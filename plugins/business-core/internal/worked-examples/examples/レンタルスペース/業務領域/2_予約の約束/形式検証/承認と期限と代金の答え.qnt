// 承認、取り下げ、期限切れ、代金の答え、打ち切りが重なっても、申込みの答えが一つに決まり、受け取った代金の行き先が残るか。
// 確かめる決まりと、性質の名前：
//   状態不変条件1「申込みの答えは一つで、一度決まれば変わらない」（申込みと成立の業務知識）     oneAnswer
//   状態不変条件2「成立した予約は、期限より前の同意と、受け取った代金の両方を持つ」（同上）     agreedHasBoth
//   状態不変条件3「成立しなかった申込みの代金は、受け取っていないか、返す義務がある」（同上）   moneyAccounted
//   出来事の順序「運営が先に受け付けた一つだけが有効」（同上）                                 firstAcceptedWins
//   前提「押さえた時間は、手放すと知らせるまで空かない」と、永続化の「一緒に確定すること」         heldWhileAlive
//   有効期間「代金の答えは、1時間までしか待たない」（同上）                                   neverStuck
//   永続化の BDD-BOOKING-AGREEMENT-028 から 030                                              oneAnswer、firstAcceptedWins、moneyAccounted
//
// どの操作も、読んで判定する一歩（read）と、確定する一歩（commit）に分ける。間に、ほかの操作が確定できる。確定する時に判定し直す。
// 受け付けた時刻は、確定した時に付ける。時刻は三つに区切る。0 は返事の期限の前、1 は期限の後、2 は代金の答えを待つ期限の後である。
// カード会社は、頼まれた後、いつ受け取っても、受け取らなくてもよい。答えは遅れても、届かなくてもよい。
// すぐ成立する部屋（instant）では、申込みを受け付けた時に同意がある。外の予定は、代金の答えより前に重なれば、その申込みを終わらせる。
// 捨てたもの：枠、金額、断り（取り下げと同じ形）。申込みは一件、同時に進む操作は二つまでである。
//
//   quint verify "承認と期限と代金の答え.qnt" --backend=tlc --invariants oneAnswer agreedHasBoth moneyAccounted firstAcceptedWins heldWhileAlive neverStuck
//   quint test "承認と期限と代金の答え.qnt"
module answer_once {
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
  action step = {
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

  // 前件に届く例
  action doIt(o: str): bool = read("y", o).then(commit("y"))
  // BDD-BOOKING-AGREEMENT-001：期限の前の承認が、期限の後に届いた代金の答えで成立する。
  run paidAfterDeadlineTest = start(false).then(doIt("approve")).then(tick).then(card("taken")).then(doIt("paid")).expect(row.ending == "agreed" and row.consentAt == 0)
  // 永続化「操作が重なったとき」の1行目：取り下げが読んだ後に、承認が先に確定する。
  run approveBeforeWithdrawTest = start(false).then(read("x", "withdraw")).then(doIt("approve")).then(commit("x")).expect(row.ending == "" and asked(row))
  // BDD-BOOKING-AGREEMENT-004：取り下げが先なら、承認は通らない。
  run withdrawBeforeApproveTest = start(false).then(read("x", "approve")).then(doIt("withdraw")).then(commit("x")).expect(row.ending == "withdrawn" and not(asked(row)))
  // BDD-BOOKING-AGREEMENT-002：期限の前に読んだ承認も、確定が期限の後なら通らない。
  run approveAtDeadlineTest = start(false).then(read("x", "approve")).then(tick).then(commit("x")).expect(not(asked(row))).then(doIt("expire")).expect(row.ending == "expired")
  // BDD-BOOKING-AGREEMENT-029：打ち切りが読んだ後に、代金の答えが先に確定する。
  run paidBeforeGiveUpTest = start(false).then(doIt("approve")).then(card("taken")).then(tick).then(tick).then(read("x", "giveUp")).then(doIt("paid")).then(commit("x"))
    .expect(row.ending == "agreed" and not(row.released))
  // BDD-BOOKING-AGREEMENT-030：代金の答えが読んだ後に、打ち切りが先に確定する。
  run giveUpBeforePaidTest = start(false).then(doIt("approve")).then(card("taken")).then(tick).then(tick).then(read("x", "paid")).then(doIt("giveUp")).then(commit("x"))
    .expect(row.ending == "unpaid" and row.refund)
  // すぐ成立する部屋で、代金の答えより前に外の予定が重なる。後から受け取れていたと分かった代金は、返す義務になる。
  run overlapBeforePaidTest = start(true).then(card("taken")).then(read("x", "paid")).then(doIt("overlap")).then(commit("x"))
    .expect(row.ending == "overlapped" and row.refund and row.released)
}
