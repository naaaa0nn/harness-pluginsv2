// 二つの減額が同時に決まり、返金の答えが失われ、カードに返せないことがあっても、返す額が多すぎも少なすぎもしないか。
// 確かめる決まりと、性質の名前：
//   題材の説明 RULE-19、壊れ方の FAIL-7  neverTooMuch、rowsCoverGap、exactWhenSettled
//
// 二つの使えなかった時間が、それぞれ1ずつ負担額を減らす。どちらの決定も、読む一歩と確定する一歩に分けた。同じ決定が、何度でも届く。
// 返金の頼みは行に残し、冪等キーは行ごとに一つである。送る処理は、いつ止まっても、後から動き出しても、何度送ってもよい。
// カード会社は、同じ冪等キーの返金を一度しか動かさず、できたかどうかも、キーごとに一つに決まる（REQ-6）。
// カードは、途中で解約されることがある。口座への振込は、一度で届くとした（振込の頼み直しは「振込の頼み直し.qnt」で調べる）。
//
//   quint verify "減額どうしと返金の頼み.qnt" --backend=tlc --invariants neverTooMuch rowsCoverGap exactWhenSettled
//   quint test "減額どうしと返金の頼み.qnt"
module reductions_and_refunds {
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
  action step = {
    nondet f = FACTS.oneOf()
    nondet i = 0.to(4).oneOf()
    any { others(f, i), commit(f), reply(i), payByBank }
  }

  val neverTooMuch = movedOut(rows) <= decided.size()
  // 返す差は、頼んだ行か、返せなかったと分かった行に、必ず残っている。
  val rowsCoverGap = counted(rows) <= decided.size() and (counted(rows) < decided.size() implies rows.indices().exists(i => rows[i].state == "failed"))
  val exactWhenSettled = rows.indices().forall(i => rows[i].state != "asked") and counted(rows) == decided.size() implies movedOut(rows) == decided.size()

  // 前件に届く例
  // 二つの減額が、どちらも「まだ返していない」と読む。
  run bothReadTest = init.then(read(1)).then(read(2)).then(commit(1)).then(commit(2)).expect(counted(rows) == 2)
  // カードに返せなかった分を、口座へ振り込む。
  run failedThenBankTest = init.then(closeCard).then(read(1)).then(commit(1)).then(arrive(0)).then(reply(0)).then(payByBank).then(arrive(1)).then(reply(1)).expect(movedOut(rows) == 1)
  // 答えの無い間に、次の減額が決まる。
  run secondWhileWaitingTest = init.then(read(1)).then(commit(1)).then(arrive(0)).then(read(2)).then(commit(2)).then(arrive(1)).then(arrive(0)).expect(movedOut(rows) == 2)
}
