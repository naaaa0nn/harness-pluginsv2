// データベースを過去の時点へ戻した後、何を確かめれば、同じ立替に二度振り込まず、答えた操作を失わずに再開できるか。
// 性質と、もとになる決まり：
//   neverPaidTwice   立替の精算の結果2と、業務制約「一つの立替に、同じお金を二度振り込まない」
//   repliedIsKnown   NFR-8。「記録した」と答えた操作は、再開した後、記録にあるか、もう一度尋ねる一覧にある
//
// 捨てたもの：金額、ほかの立替、写真、操作の番号による再送。立替は一件、手配は二件まで、ほかの操作は一件、復元は二回まで。
// 前提：操作の控えは、復元しても残る（REQ-8）。槙野は、「記録した」と示された振込だけを銀行に手配する。
//
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=step --invariants neverPaidTwice repliedIsKnown → 違反なし。設計のとおり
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
//   quint test "復元の後の再開.qnt" → 控えから戻して再開する例と、早すぎる再開、二度めの手配を拒む例
module restore_and_reopen {
  type Design = {
    logWhen: str,     // 操作の控えを残す時。beforeReply（受け付けたと答える前）、afterReply（答えた後）
    gate: str,        // 再開の条件。compare（控えと突き合わせ終える）、statement（口座に出た振込の明細がそろう）、none（条件なし）
  }
  pure val DESIGN: Design = { logWhen: "beforeReply", gate: "compare" }

  // 操作：T1とT2は、本3,960円の立替への、振込の手配の記録。Aは、貸しスタジオの明細に「別の支払い」と答えた記録。
  pure val TRANSFERS: Set[str] = Set("T1", "T2")
  pure val OPS: Set[str] = TRANSFERS.union(Set("A"))
  type Row = { op: str, kind: str }    // kind は、done（操作の記録）、sent（口座から出た）、notSent（出なかったと確かめた）

  var rows: List[Row]          // 記録DBに確定した行。確定した順
  var log: Set[str]            // データベースの外に残した、操作の控え
  var asked: Set[str]          // 復元の後に、もう一度答えてもらう一覧に載せた操作
  var replied: Set[str]        // 槙野に「記録した」と答えた操作
  var pending: Set[str]        // 記録DBに確定したが、まだ答えていない操作
  var ordered: Set[str]        // 槙野が、銀行に実際に手配した振込
  var paid: Set[str]           // 口座から出た振込。取り消せない
  var gaveUp: Set[str]         // 槙野が、銀行に手配されていないと確かめ、もう手配しない振込
  var open: bool               // 経費アプリが操作を受け付けている
  var restores: int

  def has(o: str, k: str): bool = rows.indices().exists(i => rows[i] == { op: o, kind: k })
  def waiting: Set[str] = TRANSFERS.filter(t => has(t, "done") and not(has(t, "sent")) and not(has(t, "notSent")))
  def lost: Set[str] = log.filter(o => not(has(o, "done")) and not(asked.contains(o)))

  action init = all {
    rows' = [], log' = Set(), asked' = Set(), replied' = Set(), pending' = Set(), ordered' = Set(), paid' = Set(), gaveUp' = Set(), open' = true, restores' = 0,
  }
  action keepWorld = all { gaveUp' = gaveUp, ordered' = ordered, paid' = paid, restores' = restores }
  // 記録する。手配は、結果を待っている振込が無く、まだ返していない時だけ受ける。控えは、確定の前に残す。
  action record(d: Design, o: str): bool = all {
    open, not(has(o, "done")), not(pending.contains(o)), not(replied.contains(o)),
    TRANSFERS.contains(o) implies waiting == Set() and TRANSFERS.forall(t => not(has(t, "sent"))),
    rows' = rows.append({ op: o, kind: "done" }), log' = if (d.logWhen == "beforeReply") log.union(Set(o)) else log,
    pending' = pending.union(Set(o)), replied' = replied, asked' = asked, open' = open, keepWorld,
  }
  // 控えを残した後、確定する前に止まる。控えだけが残る。
  action stopAfterLog(d: Design, o: str): bool = all {
    open, d.logWhen == "beforeReply", not(has(o, "done")), not(replied.contains(o)), not(log.contains(o)),
    log' = log.union(Set(o)), rows' = rows, pending' = pending, replied' = replied, asked' = asked, open' = open, keepWorld,
  }
  action reply(o: str): bool = all {
    open, pending.contains(o), pending' = pending.exclude(Set(o)), replied' = replied.union(Set(o)),
    rows' = rows, log' = log, asked' = asked, open' = open, keepWorld,
  }
  action logLater(d: Design, o: str): bool = all {
    d.logWhen == "afterReply", replied.contains(o), not(log.contains(o)), log' = log.union(Set(o)),
    rows' = rows, pending' = pending, replied' = replied, asked' = asked, open' = open, keepWorld,
  }
  // 槙野は、「記録した」と示された後に、銀行に手配する。経費アプリが止まっていても手配できる。口座から出るのは、次の営業日のこともある。
  action order(t: str): bool = all {
    replied.contains(t), not(ordered.contains(t)), not(gaveUp.contains(t)), gaveUp' = gaveUp, ordered' = ordered.union(Set(t)), paid' = paid, restores' = restores,
    rows' = rows, log' = log, pending' = pending, replied' = replied, asked' = asked, open' = open,
  }
  action leave(t: str): bool = all {
    ordered.contains(t), not(paid.contains(t)), paid' = paid.union(Set(t)), gaveUp' = gaveUp, ordered' = ordered, restores' = restores,
    rows' = rows, log' = log, pending' = pending, replied' = replied, asked' = asked, open' = open,
  }
  // 口座の明細が届き、口座から出たと分かる。手配の記録が無くても、立替を返した振込として残す。隔離している間も受け取る。
  action statement(t: str): bool = all {
    paid.contains(t), not(has(t, "sent")), rows' = rows.append({ op: t, kind: "sent" }),
    log' = log, pending' = pending, replied' = replied, asked' = asked, open' = open, keepWorld,
  }
  // 槙野が、銀行の取引の記録で、手配されていないと確かめる。
  action confirmNotSent(t: str): bool = all {
    open, waiting.contains(t), not(ordered.contains(t)), not(pending.contains(t)), rows' = rows.append({ op: t, kind: "notSent" }),
    log' = log, pending' = pending, replied' = replied, asked' = asked, open' = open, gaveUp' = gaveUp.union(Set(t)), ordered' = ordered, paid' = paid, restores' = restores,
  }
  // 過去の時点へ戻して隔離する。それより後に確定した行が、すべて消える。
  action restore = all {
    restores < 2, rows.length() > 0, restores' = restores + 1, open' = false, pending' = Set(), gaveUp' = gaveUp, ordered' = ordered, paid' = paid,
    nondet n = 0.to(rows.length() - 1).oneOf()
    rows' = rows.slice(0, n),
    log' = log, replied' = replied, asked' = asked,
  }
  // 控えにあって記録DBに無い操作を、一件ずつ戻す。手配は「結果を待っている」として戻し、答えは、もう一度答えてもらう一覧に載せる。
  action bringBack(o: str): bool = all {
    not(open), lost.contains(o),
    rows' = if (TRANSFERS.contains(o)) rows.append({ op: o, kind: "done" }) else rows,
    asked' = if (TRANSFERS.contains(o)) asked else asked.union(Set(o)),
    log' = log, pending' = pending, replied' = replied, open' = open, keepWorld,
  }
  action reopen(d: Design): bool = all {
    not(open), d.gate == "compare" implies lost == Set(), d.gate == "statement" implies paid.forall(t => has(t, "sent")),
    open' = true, rows' = rows, log' = log, pending' = pending, replied' = replied, asked' = asked, keepWorld,
  }
  action stepOf(d: Design): bool = {
    nondet o = OPS.oneOf()
    nondet t = TRANSFERS.oneOf()
    any { record(d, o), stopAfterLog(d, o), reply(o), logLater(d, o), order(t), leave(t), statement(t), confirmNotSent(t), restore, bringBack(o), reopen(d) }
  }
  action step = stepOf(DESIGN)
  action stepStatementOnly = stepOf({ ...DESIGN, gate: "statement" })
  action stepReopenAtOnce = stepOf({ ...DESIGN, gate: "none" })
  action stepLogAfterReply = stepOf({ ...DESIGN, logWhen: "afterReply" })

  val neverPaidTwice = paid.size() <= 1
  val repliedIsKnown = open implies replied.forall(o => has(o, "done") or asked.contains(o))

  // 12月25日（金）の夜に手配した振込の記録が、復元で消える。控えから戻すので、28日（月）に口座から出るまで、手配し直せない。
  run restoredTransferTest = init.then(record(DESIGN, "T1")).then(reply("T1")).then(order("T1")).then(restore)
    .expect(not(has("T1", "done"))).then(bringBack("T1")).then(reopen(DESIGN)).expect(waiting == Set("T1"))
    .then(leave("T1")).then(statement("T1")).expect(waiting == Set() and paid == Set("T1"))
  run secondTransferRefusedTest = init.then(record(DESIGN, "T1")).then(reply("T1")).then(order("T1")).then(restore)
    .then(bringBack("T1")).then(reopen(DESIGN)).then(record(DESIGN, "T2")).fail()
  // 控えだけが残り、手配されていなかった振込は、槙野が銀行で確かめれば、手配し直せる。
  run onlyLoggedTest = init.then(record(DESIGN, "A")).then(stopAfterLog(DESIGN, "T1")).then(restore)
    .then(bringBack("T1")).then(bringBack("A")).then(reopen(DESIGN)).expect(asked == Set("A") and waiting == Set("T1"))
    .then(confirmNotSent("T1")).then(record(DESIGN, "T2")).expect(waiting == Set("T2"))
  run reopenTooEarlyTest = init.then(record(DESIGN, "A")).then(reply("A")).then(restore).then(reopen(DESIGN)).fail()
}
