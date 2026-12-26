// 返金の失敗と、結果の遅れと、二つの操作が重なっても、返すお金を二度返さず、返し終わらないまま忘れないか（直した後）。
// 確かめる決まりと、性質の名前：
//   将来の義務「返金の結果が分からない間は、別の返し方を始めない」（変更と延長の業務知識）        neverTwice
//   将来の義務「減った代金を返す」、返すお金の「返せなくても、義務は終わらない」（同上）          dutyRemains
//   永続化「操作が重なったとき」の最後の行、BDD-BOOKING-AGREEMENT-038「振込の結果が分からない間は、もう一度振り込まない」、「返すお金を二度返さない」 neverTwice、traced
//
// 一つの操作を、読む（read）、試みの行を残す（note）、カード会社か銀行に頼む（send）に分ける。どこで止まってもよい。
// 相手の側では、頼まれた返金が、届くか、失敗する。結果の知らせは、いつまでも来ないことがある。
// 捨てたもの：カードと銀行の違い、金額。返すお金は一件、操作は二つ、試みは三回までである。
//
//   quint verify "返金のやり直し.qnt" --backend=tlc --invariants neverTwice dutyRemains traced
//   quint test "返金のやり直し.qnt"
module refund_once {
  pure val SLOTS: Set[str] = Set("x", "y")
  pure val LAST = 3
  // rows は残した試みの結果。"" は、まだ結果が分からない。real は、相手の側で起きたこと。"" は頼まれていないか、まだ決まっていない。
  var rows: int -> str
  var real: int -> str
  var sent: Set[int]
  var stage: str -> { at: str, no: int }

  pure val IDLE = { at: "", no: 0 }
  pure def canStart(r: int -> str): bool = r.keys().size() < LAST and r.keys().forall(n => r.get(n) == "failed")
  pure def nextNo(r: int -> str): int = r.keys().size() + 1

  action init = all { rows' = Map(), real' = Map(), sent' = Set(), stage' = SLOTS.mapBy(_ => IDLE) }
  action read(s: str): bool = all { stage.get(s) == IDLE, canStart(rows), stage' = stage.set(s, { at: "read", no: nextNo(rows) }), rows' = rows, real' = real, sent' = sent }
  // 試みの行を残す。確定する時に、結果を待つ試みも、届いた試みも無いことを確かめ直す。
  action note(s: str): bool = all {
    stage.get(s).at == "read",
    if (canStart(rows)) all { rows' = rows.put(nextNo(rows), ""), stage' = stage.set(s, { at: "noted", no: nextNo(rows) }) }
    else all { rows' = rows, stage' = stage.set(s, IDLE) },
    real' = real, sent' = sent,
  }
  action send(s: str): bool = all {
    stage.get(s).at == "noted", sent' = sent.union(Set(stage.get(s).no)), stage' = stage.set(s, IDLE), rows' = rows, real' = real,
  }
  action stop(s: str): bool = all { stage.get(s) != IDLE, stage' = stage.set(s, IDLE), rows' = rows, real' = real, sent' = sent }
  // 相手の側で、届くか失敗するかが決まる。
  action settle(n: int, how: str): bool = all { sent.contains(n), not(real.keys().contains(n)), real' = real.put(n, how), rows' = rows, sent' = sent, stage' = stage }
  // 試みの結果を決められるか。相手の側で決まったか、相手に尋ねて、頼まれていないと分かる。
  def settled(n: int): bool = real.keys().contains(n) or not(sent.contains(n))
  // 結果の知らせが届く。頼む前に止まった試みは、相手に尋ねると、頼まれていないと分かるので、失敗として閉じる。
  action learn(n: int): bool = all {
    rows.keys().contains(n), rows.get(n) == "", stage.get("x").no != n, stage.get("y").no != n,
    settled(n),
    rows' = rows.set(n, if (real.keys().contains(n)) real.get(n) else "failed"), real' = real, sent' = sent, stage' = stage,
  }
  action stutter = all { rows' = rows, real' = real, sent' = sent, stage' = stage }
  action step = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    any { read(s), note(s), send(s), stop(s), settle(n, how), learn(n), stutter }
  }

  val arrived = real.keys().filter(n => real.get(n) == "done")
  val neverTwice = arrived.size() <= 1
  // 返し終えたと記録しているのに、届いた返金が無い、ということが無い。
  val dutyRemains = rows.keys().exists(n => rows.get(n) == "done") implies arrived.size() == 1
  // 頼んだ返金には、必ず試みの行がある。
  val traced = sent.subseteq(rows.keys())

  // 出来事8：カードへの返金が失敗し、銀行への振込が届く。
  run cardThenBankTest = init.then(read("x")).then(note("x")).then(send("x")).then(settle(1, "failed")).then(learn(1))
    .then(read("x")).then(note("x")).then(send("x")).then(settle(2, "done")).then(learn(2)).expect(rows.get(2) == "done" and arrived == Set(2) and not(canStart(rows)))
  // BDD-BOOKING-AGREEMENT-038：二つの操作がどちらも読んだ後、一つ目だけが試みを残す。
  run twoOperatorsTest = init.then(read("x")).then(read("y")).then(note("x")).then(note("y")).expect(rows.keys() == Set(1) and stage.get("y") == IDLE)
  // 試みを残した後、頼む前に止まる。頼まれていないと分かってから、次の試みを始める。
  run stoppedBeforeSendTest = init.then(read("x")).then(note("x")).then(stop("x")).expect(not(canStart(rows))).then(learn(1)).expect(canStart(rows))
}
