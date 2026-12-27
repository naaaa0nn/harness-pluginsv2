// 変更、同意、代金の答え、取り消しが重なっても、予約の中身が一つで、受け取った代金と合い、取り消した予約に何も残らないか。
// 確かめる決まりと、性質の名前：
//   状態不変条件2「成立している予約の中身は、いつも一つである」（変更と延長の業務知識）        builtOnCurrent、paidMatches
//   状態不変条件3「一つの予約で、待っている変更は一件までである」（同上）                    oneWaiting
//   状態不変条件4「取り消した予約に、待っている変更は無い」（同上）                          nothingAfterCancel、heldExactly
//   遷移制約「成立した、成立しなかった、からは移らない」（同上）                             builtOnCurrent
//   「取り消す」の拒否条件（申込みと成立の業務知識）                                         cancelsWhatWasSeen、feeIsKnown
//   「変更を求める」の拒否条件（変更と延長の業務知識）                                         asksWhatWasSeen
//   出来事の順序「先に受け付けた一つだけが有効」（同上）                                      consentStands
//   永続化の BDD-BOOKING-AGREEMENT-031、032                                                 oneWaiting、cancelsWhatWasSeen
//
// どの操作も、読んで判定する一歩（read）と、確定する一歩（commit）に分け、確定する時に判定し直す。
// 代金は1から3の整数で表す。最初の中身の代金は2で、もう受け取っている。変更は、どちらが求めても同じ形である。
// カード会社の答えは、変更が終わった後に届くことも、届かないこともある。
// 捨てたもの：時刻、締切、枠、取消料の率、同意の要らない延長（同意と求めが続けて起きる場合と同じ）。変更は二件まで、同時に進む操作は二つまでである。
//
//   quint verify "変更と取り消しの重なり.qnt" --backend=tlc --invariants builtOnCurrent paidMatches oneWaiting nothingAfterCancel heldExactly cancelsWhatWasSeen asksWhatWasSeen consentStands feeIsKnown
//   quint test "変更と取り消しの重なり.qnt"
module change_and_cancel {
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
  action step = {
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

  // 前件に届く例
  pure def ask(s: int, n: int): Op = { op: "ask", seen: s, n: n }
  pure def on(o: str, i: int): Op = { op: o, seen: 0, n: i }
  pure def cancel(s: int): Op = { op: "cancel", seen: s, n: 0 }
  action doIt(q: Op): bool = read("y", q).then(commit("y"))
  // 出来事8：増やす変更が成立し、その後で元に減らす変更が成立する。減った分は返す義務になる。
  run upThenDownTest = init.then(doIt(ask(1, 3))).then(doIt(on("consent", 1))).then(doIt(on("paid", 1))).expect(b.terms.amount == 3 and b.received == 3)
    .then(doIt(ask(2, 2))).then(doIt(on("consent", 2))).expect(b.terms.amount == 2 and b.owed == 1 and b.held == Set(2))
  // BDD-BOOKING-AGREEMENT-015：代金を受け取れなければ、元の中身が残る。
  run failedKeepsOriginalTest = init.then(doIt(ask(1, 3))).then(doIt(on("consent", 1))).then(doIt(on("failed", 1))).expect(b.terms.no == 1 and b.held == Set(0))
  // BDD-BOOKING-AGREEMENT-031：借りる人と貸す人が、同時に変更を求める。
  run twoAsksTest = init.then(read("x", ask(1, 1))).then(doIt(ask(1, 3))).then(commit("x")).expect(b.changes.size() == 1 and b.used == 1)
  // BDD-BOOKING-AGREEMENT-032：取り消しが読んだ後に、減らす変更が成立する。
  run cancelOldTermsTest = init.then(doIt(ask(1, 1))).then(read("x", cancel(1))).then(doIt(on("consent", 1))).then(commit("x")).expect(not(b.cancelled) and b.terms.no == 2)
  // BDD-BOOKING-AGREEMENT-022：返事を待つ変更は、取り消しと一緒に終わり、後の同意は通らない。
  run cancelEndsChangeTest = init.then(doIt(ask(1, 3))).then(read("x", on("consent", 1))).then(doIt(cancel(1))).then(commit("x")).expect(b.cancelled and b.asked == Set() and b.held == Set())
  // BDD-BOOKING-AGREEMENT-023：取り消しが読んだ後に、代金を確かめ始める。取り消しは通らない。
  run cancelWhilePayingTest = init.then(doIt(ask(1, 3))).then(read("x", cancel(1))).then(doIt(on("consent", 1))).then(commit("x")).expect(not(b.cancelled) and isPaying(b))
  // 変更を求める人が中身を見た後に、別の変更が成立する。前の中身との差額では受け付けない。
  run askOldTermsTest = init.then(doIt(ask(1, 1))).then(doIt(on("decline", 1))).then(read("x", ask(1, 3))).then(doIt(ask(1, 1))).then(doIt(on("consent", 2)))
    .then(commit("x")).expect(b.terms.no == 2 and b.changes == Set())
  // 打ち切った後に取り消し、その後で代金を受け取れていたと分かる。
  run lateMoneyAfterCancelTest = init.then(doIt(ask(1, 3))).then(doIt(on("consent", 1))).then(doIt(on("giveUp", 1))).then(doIt(cancel(1))).then(doIt(on("paid", 1)))
    .expect(b.cancelled and b.owed == 1 and b.terms.no == 1)
}
