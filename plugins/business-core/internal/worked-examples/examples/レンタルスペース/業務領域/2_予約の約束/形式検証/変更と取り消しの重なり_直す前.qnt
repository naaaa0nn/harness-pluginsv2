// 変更、同意、代金の答え、取り消しが重なったとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「変更と取り消しの重なり.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module change_and_cancel_before {
  pure val SLOTS: Set[str] = Set("x", "y")
  pure val AMOUNTS: Set[int] = Set(1, 2, 3)
  pure val LAST = 2
  type Terms = { no: int, amount: int, by: int }                       // by は、中身の元になった求めの番号。最初の申込みは 0
  type Change = { id: int, base: int, amount: int, delta: int, phase: str }   // phase は waiting（返事待ち）か paying（代金待ち）
  type Book = { terms: Terms, changes: Set[Change], cancelled: bool, received: int, owed: int, held: Set[int], asked: Set[{ id: int, delta: int }], used: int }
  type Op = { op: str, seen: int, n: int }   // seen は見ていた中身の番号、n は求める代金か、変更の番号
  pure val NONE: Op = { op: "", seen: 0, n: 0 }

  var b: Book
  var reading: str -> Op
  var wrongBase: bool        // 成立した変更が、いまの中身を元にしていなかった
  var wrongSeen: bool        // 取り消した人が見ていた中身と、取り消した中身が違った
  var wrongAsk: bool         // 変更を求めた人が見ていた中身と、差額を計算した中身が違った
  var consentLost: bool      // 同意を受け付けた変更が、代金の答えか打ち切りのほかの理由で終わった
  var unknownFee: bool       // 代金を確かめている変更があるのに、取り消しが成立した

  pure def drop(k: Book, i: int): Book = k.with("changes", k.changes.filter(c => c.id != i)).with("held", k.held.exclude(Set(i)))
  pure def agree(k: Book, c: Change): Book =
    k.with("terms", { no: k.terms.no + 1, amount: c.amount, by: c.id }).with("changes", k.changes.filter(d => d.id != c.id))
      .with("held", k.held.exclude(Set(k.terms.by)))
  pure def find(k: Book, i: int): Set[Change] = k.changes.filter(c => c.id == i)
  pure def isPaying(k: Book): bool = k.changes.exists(c => c.phase == "paying")

  pure def allowed(q: Op, k: Book): bool =
    if (q.op == "ask") not(k.cancelled) and k.changes == Set() and q.seen == k.terms.no and q.n != k.terms.amount and k.used < LAST
    else if (q.op == "consent" or q.op == "decline") find(k, q.n).exists(c => c.phase == "waiting")
    else if (q.op == "paid" or q.op == "failed") k.asked.exists(a => a.id == q.n)
    else if (q.op == "giveUp") find(k, q.n).exists(c => c.phase == "paying")
    else not(k.cancelled) and q.seen == k.terms.no and not(isPaying(k))
  pure def result(q: Op, k: Book): Book =
    if (q.op == "ask")
      k.with("changes", k.changes.union(Set({ id: k.used + 1, base: k.terms.no, amount: q.n, delta: q.n - k.terms.amount, phase: "waiting" })))
        .with("held", k.held.union(Set(k.used + 1))).with("used", k.used + 1)
    else if (q.op == "consent") find(k, q.n).fold(k, (m, c) =>
      if (c.delta > 0) m.with("changes", m.changes.filter(d => d.id != c.id).union(Set(c.with("phase", "paying")))).with("asked", m.asked.union(Set({ id: c.id, delta: c.delta })))
      else agree(m, c).with("owed", m.owed - c.delta))
    else if (q.op == "decline" or q.op == "giveUp") drop(k, q.n)
    else if (q.op == "failed") drop(k, q.n).with("asked", k.asked.filter(a => a.id != q.n))
    else if (q.op == "paid") k.asked.filter(a => a.id == q.n).fold(k, (m, a) => {
      val got = m.with("asked", m.asked.exclude(Set(a))).with("received", m.received + a.delta)
      if (find(k, q.n) == Set()) got.with("owed", got.owed + a.delta) else find(k, q.n).fold(got, (g, c) => agree(g, c))
    })
    else k.with("cancelled", true).with("changes", Set()).with("held", Set())

  action init = all {
    b' = { terms: { no: 1, amount: 2, by: 0 }, changes: Set(), cancelled: false, received: 2, owed: 0, held: Set(0), asked: Set(), used: 0 },
    reading' = SLOTS.mapBy(_ => NONE), wrongBase' = false, wrongSeen' = false, wrongAsk' = false, consentLost' = false, unknownFee' = false,
  }
  action keep = all { b' = b, wrongBase' = wrongBase, wrongSeen' = wrongSeen, wrongAsk' = wrongAsk, consentLost' = consentLost, unknownFee' = unknownFee }
  action read(s: str, q: Op): bool = all { reading.get(s) == NONE, allowed(q, b), reading' = reading.set(s, q), keep }
  action stop(s: str): bool = all { reading.get(s) != NONE, reading' = reading.set(s, NONE), keep }
  action write(s: str, ok: bool, after: Book): bool = {
    val q = reading.get(s)
    all {
      q != NONE, reading' = reading.set(s, NONE), b' = if (ok) after else b,
      wrongBase' = (wrongBase or (ok and after.terms.no != b.terms.no and find(b, after.terms.by).exists(c => c.base != b.terms.no))),
      wrongSeen' = (wrongSeen or (ok and q.op == "cancel" and q.seen != b.terms.no)),
      wrongAsk' = (wrongAsk or (ok and q.op == "ask" and q.seen != b.terms.no)),
      consentLost' = (consentLost or (ok and not(Set("paid", "failed", "giveUp").contains(q.op))
        and b.changes.exists(c => c.phase == "paying" and not(after.changes.contains(c))))),
      unknownFee' = (unknownFee or (ok and q.op == "cancel" and isPaying(b))),
    }
  }
  action commit(s: str): bool = write(s, allowed(reading.get(s), b), result(reading.get(s), b))
  action stutter = all { keep, reading' = reading }
  pure val ALL: Set[Op] = Set(
    tuples(Set("ask"), 1.to(LAST + 1), AMOUNTS).map(((o, s, n)) => { op: o, seen: s, n: n }),
    tuples(Set("consent", "decline", "paid", "failed", "giveUp"), 1.to(LAST)).map(((o, n)) => { op: o, seen: 0, n: n }),
    1.to(LAST + 1).map(s => { op: "cancel", seen: s, n: 0 }),
  ).flatten()
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet s = SLOTS.oneOf()
    nondet q = ALL.oneOf()
    any { read(s, q), commit(s), stop(s), stutter }
  }

  val builtOnCurrent = not(wrongBase)
  // 受け取った代金から返す義務を引くと、いまの中身の代金になる。
  val paidMatches = b.received - b.owed == b.terms.amount
  val oneWaiting = b.changes.size() <= 1
  val nothingAfterCancel = b.cancelled implies b.changes == Set()
  // 押さえている時間は、いまの中身と、待っている変更のものだけである。
  val heldExactly = b.held == (if (b.cancelled) Set() else Set(b.terms.by).union(b.changes.map(c => c.id)))
  val cancelsWhatWasSeen = not(wrongSeen)
  val asksWhatWasSeen = not(wrongAsk)
  val consentStands = not(consentLost)
  val feeIsKnown = not(unknownFee)

  action others(s: str, q: Op): bool = any { read(s, q), stop(s), stutter }
  def ok(r: Op): bool = allowed(r, b)
  // 確定する時に判定し直さない。
  action stepAsRead = {
    nondet s = SLOTS.oneOf()
    nondet q = ALL.oneOf()
    any { others(s, q), write(s, true, result(reading.get(s), b)) }
  }
  // 待っている変更があっても、次の変更を受け付ける。
  def okAskAgain(r: Op): bool = ok(r) or (r.op == "ask" and not(b.cancelled) and r.seen == b.terms.no and r.n != b.terms.amount and b.used < LAST)
  action stepAskAgain = {
    nondet s = SLOTS.oneOf()
    nondet q = ALL.oneOf()
    any { others(s, q), write(s, okAskAgain(reading.get(s)), result(reading.get(s), b)) }
  }
  // 求めた人が見ていた中身と、いまの中身が違っても、変更を受け付ける。
  def okAskAny(r: Op): bool = ok(r) or (r.op == "ask" and not(b.cancelled) and b.changes == Set() and r.n != b.terms.amount and b.used < LAST)
  action stepAskAnyTerms = {
    nondet s = SLOTS.oneOf()
    nondet q = ALL.oneOf()
    any { others(s, q), write(s, okAskAny(reading.get(s)), result(reading.get(s), b)) }
  }
  // 取り消す人が見ていた中身と、いまの中身が違っても、取り消しを受け付ける。
  def okCancelAny(r: Op): bool = ok(r) or (r.op == "cancel" and not(b.cancelled) and not(isPaying(b)))
  action stepCancelAnyTerms = {
    nondet s = SLOTS.oneOf()
    nondet q = ALL.oneOf()
    any { others(s, q), write(s, okCancelAny(reading.get(s)), result(reading.get(s), b)) }
  }
  // 変更の代金を確かめている間も、取り消しを受け付ける。
  def okCancelPaying(r: Op): bool = ok(r) or (r.op == "cancel" and not(b.cancelled) and r.seen == b.terms.no)
  action stepCancelWhilePaying = {
    nondet s = SLOTS.oneOf()
    nondet q = ALL.oneOf()
    any { others(s, q), write(s, okCancelPaying(reading.get(s)), result(reading.get(s), b)) }
  }
  // 取り消しても、待っている変更を終わらせない。
  action stepCancelLeaves = {
    nondet s = SLOTS.oneOf()
    nondet q = ALL.oneOf()
    any { others(s, q), write(s, ok(reading.get(s)), if (reading.get(s).op == "cancel") b.with("cancelled", true).with("held", b.held.exclude(Set(b.terms.by))) else result(reading.get(s), b)) }
  }
  // 同意を受け付けた後でも、断りと取り下げを受け付ける。
  def okDeclineLate(r: Op): bool = ok(r) or (r.op == "decline" and find(b, r.n) != Set())
  action stepDeclineAfterConsent = {
    nondet s = SLOTS.oneOf()
    nondet q = ALL.oneOf()
    any { others(s, q), write(s, okDeclineLate(reading.get(s)), result(reading.get(s), b)) }
  }
  // 増える代金の答えを待たず、同意した時に中身を替える。
  def agreedUnpaid(r: Op): Book = if (r.op == "consent") find(b, r.n).fold(b, (m, c) => if (c.delta > 0) agree(m, c).with("asked", m.asked.union(Set({ id: c.id, delta: c.delta }))) else result(r, b)) else result(r, b)
  action stepAgreeUnpaid = {
    nondet s = SLOTS.oneOf()
    nondet q = ALL.oneOf()
    any { others(s, q), write(s, ok(reading.get(s)), agreedUnpaid(reading.get(s))) }
  }
  // 変更が終わった後に受け取れたと分かった代金を、返す義務として残さない。
  action stepDropLate = {
    nondet s = SLOTS.oneOf()
    nondet q = ALL.oneOf()
    any { others(s, q), write(s, ok(reading.get(s)), if (reading.get(s).op == "paid" and find(b, reading.get(s).n) == Set()) result(reading.get(s), b).with("owed", b.owed) else result(reading.get(s), b)) }
  }
  // 変更が成立しても、元の中身で押さえた時間を手放さない。
  action stepKeepOldHold = {
    nondet s = SLOTS.oneOf()
    nondet q = ALL.oneOf()
    any { others(s, q), write(s, ok(reading.get(s)), if (result(reading.get(s), b).terms.no != b.terms.no) result(reading.get(s), b).with("held", b.held) else result(reading.get(s), b)) }
  }
}
