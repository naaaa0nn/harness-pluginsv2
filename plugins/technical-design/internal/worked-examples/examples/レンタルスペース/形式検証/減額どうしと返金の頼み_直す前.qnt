// 減額どうしと、返金の頼みが重なるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「減額どうしと返金の頼み.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module reductions_and_refunds_before {
  // state は、asked（頼んだ。答えは無い）、done、failed。moved は、相手の側で起きたこと。
  type Row = { amount: int, bank: bool, state: str, moved: str }
  type Read = { fact: int, counted: int }
  pure val FACTS: Set[int] = Set(1, 2)
  var decided: Set[int]        // 確定した減額
  var rows: List[Row]
  var reads: int -> Set[Read]
  var cardWorks: bool

  action init = all { decided' = Set(), rows' = List(), reads' = FACTS.mapBy(f => Set()), cardWorks' = true }
  pure def total(rs: List[Row], p: Row => bool): int = rs.foldl(0, (n, r) => if (p(r)) n + r.amount else n)
  // 答えの来ていない返金も、返したものに数える。
  pure def counted(rs: List[Row]): int = total(rs, r => r.state != "failed")
  pure def movedOut(rs: List[Row]): int = total(rs, r => r.moved == "done")

  action read(f: int): bool = all { reads.get(f) == Set(), reads' = reads.set(f, Set({ fact: f, counted: counted(rows) })), decided' = decided, rows' = rows, cardWorks' = cardWorks }
  action addRow(amount: int, bank: bool): bool =
    if (amount > 0) all { rows.length() < 5, rows' = rows.append({ amount: amount, bank: bank, state: "asked", moved: "none" }) } else rows' = rows
  action commitWith(f: int, sofar: int): bool = all {
    reads.get(f) != Set(), reads' = reads.set(f, Set()), decided' = decided.union(Set(f)), cardWorks' = cardWorks,
    if (f.in(decided)) rows' = rows else addRow(decided.union(Set(f)).size() - sofar, false),
  }
  // 予約の行をロックした後に、返した額を読み直す。
  action commit(f: int): bool = commitWith(f, counted(rows))
  action keepDecided = all { decided' = decided, reads' = reads }
  // 頼みが相手に届く。初めに届いた時に、できたかどうかが決まる。
  action arrive(i: int): bool = all {
    i < rows.length(), rows' = if (rows[i].moved == "none") rows.replaceAt(i, { ...rows[i], moved: if (rows[i].bank or cardWorks) "done" else "failed" }) else rows,
    keepDecided, cardWorks' = cardWorks,
  }
  action reply(i: int): bool = all {
    i < rows.length(), rows[i].moved != "none", rows' = rows.replaceAt(i, { ...rows[i], state: rows[i].moved }), keepDecided, cardWorks' = cardWorks,
  }
  // 返せなかったと分かった分を、口座へ振り込む。
  action payByBankWith(sofar: int): bool = all { rows.indices().exists(i => rows[i].state == "failed"), addRow(decided.size() - sofar, true), keepDecided, cardWorks' = cardWorks }
  action payByBank = payByBankWith(counted(rows))
  action closeCard = all { cardWorks, cardWorks' = false, rows' = rows, keepDecided }
  action others(f: int, i: int): bool = any { read(f), arrive(i), closeCard }
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet f = FACTS.oneOf()
    nondet i = 0.to(4).oneOf()
    any { others(f, i), commit(f), reply(i), payByBank }
  }

  val neverTooMuch = movedOut(rows) <= decided.size()
  // 返す差は、頼んだ行か、返せなかったと分かった行に、必ず残っている。
  val rowsCoverGap = counted(rows) <= decided.size() and (counted(rows) < decided.size() implies rows.indices().exists(i => rows[i].state == "failed"))
  val exactWhenSettled = rows.indices().forall(i => rows[i].state != "asked") and counted(rows) == decided.size() implies movedOut(rows) == decided.size()

  action allOf(commitOf: int => bool, replyOf: int => bool, bankOf: int => bool): bool = {
    nondet f = FACTS.oneOf()
    nondet i = 0.to(4).oneOf()
    any { others(f, i), commitOf(f), replyOf(i), bankOf(0) }
  }
  // 返した額を、ロックの前に読んだまま使う。
  action stepReturnedAsRead = allOf(f => { nondet r = reads.get(f).oneOf() commitWith(f, r.counted) }, i => reply(i), z => payByBank)
  // 答えの来ていない返金を、返したものに数えない。
  pure def doneOnly(rs: List[Row]): int = total(rs, r => r.state == "done")
  action stepCountDoneOnly = allOf(f => commitWith(f, doneOnly(rows)), i => reply(i), z => payByBank)
  // 答えが来なければ、返せなかったとみなす。
  action guessFailed(i: int): bool = all { i < rows.length(), rows[i].state == "asked", rows' = rows.replaceAt(i, { ...rows[i], state: "failed" }), keepDecided, cardWorks' = cardWorks }
  action stepSilenceIsFailure = allOf(f => commit(f), i => guessFailed(i), z => payByBank)
  // 頼めば、答えを待たずに返し終えたとみなす。
  action guessDone(i: int): bool = all { i < rows.length(), rows[i].state == "asked", rows' = rows.replaceAt(i, { ...rows[i], state: "done" }), keepDecided, cardWorks' = cardWorks }
  action stepSilenceIsSuccess = allOf(f => commit(f), i => guessDone(i), z => payByBank)
  // 減額だけを確定し、返金の行を足す前に止まる。再開した処理は、減額がもうあるので何もしない。
  action factOnly(f: int): bool = all { reads.get(f) != Set(), reads' = reads.set(f, Set()), decided' = decided.union(Set(f)), rows' = rows, cardWorks' = cardWorks }
  action stepRowLater = allOf(f => any { commit(f), factOnly(f) }, i => reply(i), z => payByBank)
}
