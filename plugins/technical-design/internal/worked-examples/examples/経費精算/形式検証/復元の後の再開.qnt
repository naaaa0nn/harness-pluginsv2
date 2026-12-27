// データベースを過去の時点へ戻した後、何を確かめれば、同じ立替に二度振り込まず、答えた操作を失わずに再開できるか。
// 性質と、もとになる決まり：
//   neverPaidTwice      RULE-14「返すべき金額までで、一度だけ」
//   repliedIsKnown      NFR-8。「記録した」と答えた操作は、再開した後、記録にあるか、本人が確かめ直す一覧にある
//   refusedStaysRefused RULE-14「結果を待っている振込は一件まで」。拒んだ手配が、復元の後に、結果を待っている振込として戻らない
//   decisionHeeded      RULE-14「返すべき金額は、私用分を引いた額」。「私用分だ」と決めて「記録した」と答えた後は、それを確かめ直さないまま、手配を受けない
//
// 捨てたもの：金額、ほかの立替、写真、同じ冪等キーでの送り直し。立替は一件、手配は二件まで、全額を私用分とする決定は一件、復元は二回まで。
// 立替は、申請から30日たち、仕事に必要かが決まっていなくても認めたことになっているとする。30日を数える間は捨てた。
// 前提：操作の控えは、復元しても残る（REQ-8）。槙野は、「記録した」と示された振込だけを銀行に手配し、手配したかを事実のとおりに答える。
//
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=step --invariants neverPaidTwice repliedIsKnown refusedStaysRefused decisionHeeded → 違反なし。設計のとおり
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepDecisionNotHeld --invariants decisionHeeded
//     → 違反。消えた「私用分だ」という決定を一覧に載せるだけだと、槙野が確かめ直す前に、相良への振込を手配できる。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepAfterPoint --invariants neverPaidTwice
//     → 違反。戻した時点より後の控えだけを調べると、控えを残した後、確定する前の時点へ戻した時に、消えた手配を見落とす。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepAfterPoint --invariants repliedIsKnown
//     → 違反。同じく、答えた操作が、記録にも一覧にも無い。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepBackAsWaiting --invariants neverPaidTwice repliedIsKnown → 違反なし。控えの手配を自動で戻しても、二度は振り込まない
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepBackAsWaiting --invariants refusedStaysRefused
//     → 違反。しかし、拒んだ手配まで、結果を待っている振込になる。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepStatementOnly --invariants neverPaidTwice
//     → 違反。口座に出た振込の明細がそろったら再開すると、手配したがまだ口座から出ていない振込を知らず、もう一度手配する。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepStatementOnly --invariants repliedIsKnown
//     → 違反。同じく、失われた答えに気づかない。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepReopenAtOnce --invariants neverPaidTwice
//     → 違反。何も確かめずに再開すると、もう一度手配する。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepLogAfterReply --invariants neverPaidTwice
//     → 違反。控えを、答えた後に残すと、控えの無い手配が復元で消える。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepLogAfterReply --invariants repliedIsKnown
//     → 違反。同じく、失われた操作が一覧に載らない。
//   quint test "復元の後の再開.qnt" → 境目で消えた手配を確かめ直す例、拒んだ手配が戻らない例、控えだけが残った例、早すぎる再開を拒む例、消えた決定を確かめ直す例
module restore_and_reopen {
  type Design = {
    logWhen: str,     // 操作の控えを残す時。beforeCommit（判定と確定の前）、afterReply（答えた後）
    compares: str,    // 復元の後に調べる控え。all（残っている控えのすべて）、afterPoint（控えの時刻が、戻した時点より後のもの）
    lostTransfer: str,// 控えにだけある振込の手配。ask（槙野に確かめる一覧に載せる）、waiting（結果を待っている振込として戻す）
    gate: str,        // 再開の条件。compare（調べた控えが、すべて記録か一覧にある）、statement（口座に出た振込の明細がそろう）、none（条件なし）
    holdsDecision: bool, // 一覧に、確かめ終えていない決定があれば、その立替への手配を受けない
  }
  pure val DESIGN: Design = { logWhen: "beforeCommit", compares: "all", lostTransfer: "ask", gate: "compare", holdsDecision: true }

  // 操作：T1とT2は、本3,960円の立替への、振込の手配の記録。Nは、その本の全額を私用分だと決めた記録。
  pure val TRANSFERS: Set[str] = Set("T1", "T2")
  pure val OPS: Set[str] = TRANSFERS.union(Set("N"))
  // 起きた順に並べる。復元は、この並びの途中へ戻す。
  //   logged は、控えを残した時点の目印である。控えそのものは log にあり、復元しても消えない。
  //   ほかはデータベースの行。done（操作の記録）、refused（拒んだ記録）、asked（もう一度確かめる一覧）、sent（口座から出た）、notSent（出なかったと確かめた。決定なら、取りやめた）
  type Row = { op: str, kind: str }

  var rows: List[Row]
  var log: Set[str]            // データベースの外に残した、操作の控え
  var begun: Set[str]          // 控えを残したが、まだ確定していない操作
  var pending: Set[str]        // 確定したが、まだ答えていない操作
  var replied: Set[str]        // 槙野に「記録した」と答えた操作
  var refused: Set[str]        // 拒んだ操作。実際に起きたこととして残し、復元で消さない
  var ordered: Set[str]        // 槙野が、銀行に実際に手配した振込
  var paid: Set[str]           // 口座から出た振込。取り消せない
  var gaveUp: Set[str]         // 槙野が、銀行に手配していないと確かめ、もう手配しない振込
  var open: bool               // 経費アプリが操作を受け付けている
  var restores: int
  var against: bool            // 答えた決定が消え、確かめ直していない間に、手配を受けた

  def has(o: str, k: str): bool = rows.indices().exists(i => rows[i] == { op: o, kind: k })
  def waiting: Set[str] = TRANSFERS.filter(t => has(t, "done") and not(has(t, "sent")) and not(has(t, "notSent")))
  def unanswered: Set[str] = TRANSFERS.filter(t => has(t, "asked") and not(has(t, "done")) and not(has(t, "sent")) and not(has(t, "notSent")))
  def missing(d: Design): Set[str] = log.filter(o => not(has(o, "done")) and not(has(o, "refused")) and not(has(o, "asked"))
    and (d.compares == "afterPoint" implies not(has(o, "logged"))))
  def lostDecision: bool = not(has("N", "done")) and not(has("N", "notSent"))
  // 手配を受けてよいか。私用分だと決めていれば、返すべき金額は0円である。結果を待っている振込、確かめ終えていない手配、口座から出た振込が、どれも無い。
  def acceptable(d: Design, o: str): bool = TRANSFERS.contains(o) implies and {
    not(has("N", "done")), d.holdsDecision implies not(has("N", "asked") and lostDecision),
    waiting == Set(), unanswered == Set(), TRANSFERS.forall(t => not(has(t, "sent"))),
  }

  action init = all {
    rows' = [], log' = Set(), begun' = Set(), pending' = Set(), replied' = Set(), refused' = Set(),
    ordered' = Set(), paid' = Set(), gaveUp' = Set(), open' = true, restores' = 0, against' = false,
  }
  action keepWorld = all { ordered' = ordered, paid' = paid, gaveUp' = gaveUp, restores' = restores, against' = against }
  action keepOps = all { begun' = begun, pending' = pending, replied' = replied, refused' = refused, log' = log }

  // 操作を受け取り、判定の前に控えを残す。同じ立替への二つの手配が、別の端末から続けて届いてもよい。
  action begin(d: Design, o: str): bool = all {
    open, not(begun.contains(o)), not(log.contains(o)), not(replied.contains(o)), not(refused.contains(o)), not(has(o, "done")),
    begun' = begun.union(Set(o)),
    if (d.logWhen == "beforeCommit") all { log' = log.union(Set(o)), rows' = rows.append({ op: o, kind: "logged" }) } else all { log' = log, rows' = rows },
    pending' = pending, replied' = replied, refused' = refused, open' = open, keepWorld,
  }
  // ロックの後に判定し、確定する。拒んだことも、冪等キーと一緒に残す。
  action commit(d: Design, o: str): bool = all {
    open, begun.contains(o), begun' = begun.exclude(Set(o)), log' = log, replied' = replied, open' = open,
    ordered' = ordered, paid' = paid, gaveUp' = gaveUp, restores' = restores,
    against' = (against or (TRANSFERS.contains(o) and acceptable(d, o) and replied.contains("N") and lostDecision)),
    if (acceptable(d, o)) all { rows' = rows.append({ op: o, kind: "done" }), pending' = pending.union(Set(o)), refused' = refused }
    else all { rows' = rows.append({ op: o, kind: "refused" }), pending' = pending, refused' = refused.union(Set(o)) },
  }
  // 控えを残した後、確定する前に止まる。控えだけが残る。
  action stop(o: str): bool = all {
    begun.contains(o), begun' = begun.exclude(Set(o)), rows' = rows, log' = log, pending' = pending, replied' = replied, refused' = refused, open' = open, keepWorld,
  }
  action reply(o: str): bool = all {
    open, pending.contains(o), pending' = pending.exclude(Set(o)), replied' = replied.union(Set(o)),
    rows' = rows, log' = log, begun' = begun, refused' = refused, open' = open, keepWorld,
  }
  action logLater(d: Design, o: str): bool = all {
    d.logWhen == "afterReply", replied.contains(o), not(log.contains(o)), log' = log.union(Set(o)),
    rows' = rows, begun' = begun, pending' = pending, replied' = replied, refused' = refused, open' = open, keepWorld,
  }
  // 槙野は、「記録した」と示された後に、銀行に手配する。経費アプリが止まっていても手配できる。口座から出るのは、次の営業日のこともある。
  action order(t: str): bool = all {
    replied.contains(t), not(ordered.contains(t)), not(gaveUp.contains(t)), ordered' = ordered.union(Set(t)),
    paid' = paid, gaveUp' = gaveUp, restores' = restores, against' = against, rows' = rows, open' = open, keepOps,
  }
  action leave(t: str): bool = all {
    ordered.contains(t), not(paid.contains(t)), paid' = paid.union(Set(t)),
    ordered' = ordered, gaveUp' = gaveUp, restores' = restores, against' = against, rows' = rows, open' = open, keepOps,
  }
  // 口座の明細が届き、口座から出たと分かる。手配の記録が無くても、立替を返した振込として残す。隔離している間も受け取る。
  action statement(t: str): bool = all {
    paid.contains(t), not(has(t, "sent")), rows' = rows.append({ op: t, kind: "sent" }), open' = open, keepOps, keepWorld,
  }
  // 槙野が、銀行の取引の記録で確かめて答える。手配していれば、結果を待っている振込になる。していなければ、もう手配しない。
  action answer(t: str): bool = all {
    open, unanswered.contains(t) or (waiting.contains(t) and not(ordered.contains(t)) and not(pending.contains(t))),
    rows' = rows.append({ op: t, kind: if (ordered.contains(t)) "done" else "notSent" }),
    gaveUp' = if (ordered.contains(t)) gaveUp else gaveUp.union(Set(t)),
    ordered' = ordered, paid' = paid, restores' = restores, against' = against, open' = open, keepOps,
  }
  // 槙野が、消えた決定について、同じでよいか、取りやめるかを答える。
  action confirm(same: bool): bool = all {
    open, has("N", "asked"), lostDecision, rows' = rows.append({ op: "N", kind: if (same) "done" else "notSent" }), open' = open, keepOps, keepWorld,
  }
  // 過去の時点へ戻して隔離する。それより後のデータベースの行が、すべて消える。
  action restore = all {
    restores < 2, rows.length() > 0, restores' = restores + 1, open' = false, begun' = Set(), pending' = Set(),
    nondet n = 0.to(rows.length() - 1).oneOf()
    rows' = rows.slice(0, n),
    log' = log, replied' = replied, refused' = refused, ordered' = ordered, paid' = paid, gaveUp' = gaveUp, against' = against,
  }
  // 控えにだけある操作を、一件ずつ一覧に載せる。
  action bringBack(d: Design, o: str): bool = all {
    not(open), missing(d).contains(o),
    rows' = rows.append({ op: o, kind: if (d.lostTransfer == "waiting" and TRANSFERS.contains(o)) "done" else "asked" }),
    open' = open, keepOps, keepWorld,
  }
  action reopen(d: Design): bool = all {
    not(open), d.gate == "compare" implies missing(d) == Set(), d.gate == "statement" implies paid.forall(t => has(t, "sent")),
    open' = true, rows' = rows, keepOps, keepWorld,
  }
  action stepOf(d: Design): bool = {
    nondet o = OPS.oneOf()
    nondet t = TRANSFERS.oneOf()
    any { begin(d, o), commit(d, o), stop(o), reply(o), logLater(d, o), order(t), leave(t), statement(t), answer(t), confirm(true), confirm(false), restore, bringBack(d, o), reopen(d) }
  }
  action step = stepOf(DESIGN)
  action stepDecisionNotHeld = stepOf({ ...DESIGN, holdsDecision: false })
  action stepAfterPoint = stepOf({ ...DESIGN, compares: "afterPoint" })
  action stepBackAsWaiting = stepOf({ ...DESIGN, lostTransfer: "waiting" })
  action stepStatementOnly = stepOf({ ...DESIGN, gate: "statement" })
  action stepReopenAtOnce = stepOf({ ...DESIGN, gate: "none" })
  action stepLogAfterReply = stepOf({ ...DESIGN, logWhen: "afterReply" })

  val neverPaidTwice = paid.size() <= 1
  val repliedIsKnown = open implies replied.forall(o => has(o, "done") or has(o, "asked"))
  val refusedStaysRefused = refused.forall(o => not(has(o, "done")))
  val decisionHeeded = not(against)

  // 手配の控えは20時16分59秒、確定は20時17分1秒。20時17分へ戻すと、控えの目印は残り、手配の記録だけが消える。
  run boundaryTest = init.then(begin(DESIGN, "T1")).then(commit(DESIGN, "T1")).then(reply("T1")).then(order("T1"))
    .then(all { rows' = rows.slice(0, 1), restores' = 1, open' = false, begun' = Set(), pending' = Set(), log' = log, replied' = replied, refused' = refused, ordered' = ordered, paid' = paid, gaveUp' = gaveUp, against' = against })
    .expect(has("T1", "logged") and not(has("T1", "done")) and missing({ ...DESIGN, compares: "afterPoint" }) == Set() and missing(DESIGN) == Set("T1"))
    .then(bringBack(DESIGN, "T1")).then(reopen(DESIGN)).expect(unanswered == Set("T1"))
    .then(begin(DESIGN, "T2")).then(commit(DESIGN, "T2")).expect(has("T2", "refused"))
    .then(answer("T1")).expect(waiting == Set("T1")).then(leave("T1")).then(statement("T1")).expect(waiting == Set() and paid == Set("T1"))
  // 別の端末からの二つめの手配は拒まれる。復元の後も、手配していないと槙野が答えるまで、次の手配を受けない。
  run refusedTest = init.then(begin(DESIGN, "T1")).then(begin(DESIGN, "T2")).then(commit(DESIGN, "T1")).then(commit(DESIGN, "T2"))
    .expect(waiting == Set("T1") and refused == Set("T2")).then(reply("T1")).then(order("T1"))
    .then(all { rows' = [], restores' = 1, open' = false, begun' = Set(), pending' = Set(), log' = log, replied' = replied, refused' = refused, ordered' = ordered, paid' = paid, gaveUp' = gaveUp, against' = against })
    .then(bringBack(DESIGN, "T1")).then(bringBack(DESIGN, "T2")).then(reopen(DESIGN)).then(answer("T1")).then(answer("T2"))
    .expect(waiting == Set("T1") and has("T2", "notSent"))
  // 控えだけが残り、手配されていなかった振込は、槙野が確かめれば、手配し直せる。
  run onlyLoggedTest = init.then(begin(DESIGN, "T1")).then(stop("T1"))
    .then(all { rows' = [], restores' = 1, open' = false, begun' = Set(), pending' = Set(), log' = log, replied' = replied, refused' = refused, ordered' = ordered, paid' = paid, gaveUp' = gaveUp, against' = against })
    .then(bringBack(DESIGN, "T1")).then(reopen(DESIGN)).then(answer("T1")).then(begin(DESIGN, "T2")).then(commit(DESIGN, "T2")).expect(waiting == Set("T2"))
  run reopenTooEarlyTest = init.then(begin(DESIGN, "N")).then(commit(DESIGN, "N")).then(reply("N")).then(restore).then(reopen(DESIGN)).fail()
  // 消えた「私用分だ」という決定を確かめ直すまで、手配を受けない。同じでよいと答えれば、その後も受けない。
  run lostDecisionTest = init.then(begin(DESIGN, "N")).then(commit(DESIGN, "N")).then(reply("N"))
    .then(all { rows' = [], restores' = 1, open' = false, begun' = Set(), pending' = Set(), log' = log, replied' = replied, refused' = refused, ordered' = ordered, paid' = paid, gaveUp' = gaveUp, against' = against })
    .then(bringBack(DESIGN, "N")).then(reopen(DESIGN))
    .then(begin(DESIGN, "T1")).then(commit(DESIGN, "T1")).expect(has("T1", "refused"))
    .then(confirm(true)).then(begin(DESIGN, "T2")).then(commit(DESIGN, "T2")).expect(has("T2", "refused"))
  // 決定を取りやめれば、手配できる。
  run decisionChangedTest = init.then(begin(DESIGN, "N")).then(commit(DESIGN, "N")).then(reply("N"))
    .then(all { rows' = [], restores' = 1, open' = false, begun' = Set(), pending' = Set(), log' = log, replied' = replied, refused' = refused, ordered' = ordered, paid' = paid, gaveUp' = gaveUp, against' = against })
    .then(bringBack(DESIGN, "N")).then(reopen(DESIGN))
    .then(confirm(false)).then(begin(DESIGN, "T1")).then(commit(DESIGN, "T1")).expect(waiting == Set("T1"))
}
