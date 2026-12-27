// 返金の失敗と、結果の遅れと、二つの操作が重なっても、返すお金を二度返さず、返し終わらないまま止まらないか。
// 確かめる決まりと、性質の名前：
//   将来の義務「返金の結果が分からない間は、別の返し方を始めない」（変更と延長の業務知識）        neverTwice
//   将来の義務「減った代金を返す」、返すお金の「返せなくても、義務は終わらない」（同上）          dutyRemains
//   永続化の BDD-BOOKING-AGREEMENT-038、「返すお金を二度返さない」                              neverTwice、traced、resolves
//
// 一つの操作を、読む（read）、試みの行を残す（note）、カード会社か銀行に頼む（send）に分ける。どこで止まってもよい。
// 止まったと見えた操作が、後から動き出してもよい。結果の分からないカードへの返金は、ほかの操作が同じ番号で頼み直す（ask）。
// 相手の側では、頼まれた返金が、届くか、失敗する。結果の知らせは、いつまでも来ないことがある。カード会社は、同じ番号で何度頼まれても、一度しか動かさない。
// 返し方は、カード（card）か、銀行への振込（bank）である。振込は頼み直さず、振込日の締め切りを過ぎてから尋ねる。過ぎた頼みは、銀行が断る。
// 捨てたもの：金額。返すお金は一件、操作は二つ、試みは三回までである。
//
//   quint verify "返金のやり直し.qnt" --backend=tlc --invariants neverTwice dutyRemains traced
//   quint verify "返金のやり直し.qnt" --backend=tlc --temporal resolves
//   quint test "返金のやり直し.qnt"
module refund_once {
  pure val SLOTS: Set[str] = Set("x", "y")
  pure val LAST = 3
  // rows は残した試みの結果。"" は、まだ結果が分からない。real は、相手の側で起きたこと。"" は頼まれていないか、まだ決まっていない。
  var rows: int -> str
  var real: int -> str
  var sent: Set[int]
  var route: int -> str
  var past: Set[int]          // 振込日の締め切りを過ぎた振込
  var stage: str -> { at: str, no: int }

  pure val IDLE = { at: "", no: 0 }
  pure def canStart(r: int -> str): bool = r.keys().size() < LAST and r.keys().forall(n => r.get(n) == "failed")
  pure def nextNo(r: int -> str): int = r.keys().size() + 1

  action init = all { rows' = Map(), real' = Map(), sent' = Set(), route' = Map(), past' = Set(), stage' = SLOTS.mapBy(_ => IDLE) }
  action read(s: str): bool = all { keepRoute, stage.get(s) == IDLE, canStart(rows), stage' = stage.set(s, { at: "read", no: nextNo(rows) }), rows' = rows, real' = real, sent' = sent }
  // 試みの行を残す。確定する時に、結果を待つ試みも、届いた試みも無いことを確かめ直す。
  action note(s: str): bool = { nondet w = Set("card", "bank").oneOf() noteBy(s, w) }
  action noteBy(s: str, w: str): bool = all {
    stage.get(s).at == "read", past' = past,
    if (canStart(rows)) all { rows' = rows.put(nextNo(rows), ""), route' = route.put(nextNo(rows), w), stage' = stage.set(s, { at: "noted", no: nextNo(rows) }) }
    else all { rows' = rows, route' = route, stage' = stage.set(s, IDLE) },
    real' = real, sent' = sent,
  }
  // 締め切りを過ぎた振込の頼みは、銀行が断る。
  action send(s: str): bool = all {
    stage.get(s).at == "noted", sent' = if (past.contains(stage.get(s).no)) sent else sent.union(Set(stage.get(s).no)), keepRoute, stage' = stage.set(s, IDLE), rows' = rows, real' = real,
  }
  action stop(s: str): bool = all { keepRoute, stage.get(s) != IDLE, stage' = stage.set(s, IDLE), rows' = rows, real' = real, sent' = sent }
  // 相手の側で、届くか失敗するかが決まる。
  action settle(n: int, how: str): bool = all { keepRoute, sent.contains(n), not(real.keys().contains(n)), real' = real.put(n, how), rows' = rows, sent' = sent, stage' = stage }
  action keepRoute = all { route' = route, past' = past }
  // 振込日の締め切りが過ぎる。
  action deadline(n: int): bool = all { isBank(n), not(past.contains(n)), past' = past.union(Set(n)), route' = route, rows' = rows, real' = real, sent' = sent, stage' = stage }
  def isBank(n: int): bool = route.keys().contains(n) and route.get(n) == "bank"
  // 結果の分からないカードへの返金を、同じ番号で頼み直す。
  def canAsk(n: int): bool = rows.keys().contains(n) and rows.get(n) == ""
  action ask(n: int): bool = all { canAsk(n), not(isBank(n)), keepRoute, sent' = sent.union(Set(n)), rows' = rows, real' = real, stage' = stage }
  // 結果の知らせが届く。締め切りの後に尋ね、受け付けていないと分かった振込は、できなかったとする。
  action learn(n: int): bool = all {
    canAsk(n), real.keys().contains(n) or (past.contains(n) and not(sent.contains(n))), keepRoute,
    rows' = rows.set(n, if (real.keys().contains(n)) real.get(n) else "failed"), real' = real, sent' = sent, stage' = stage,
  }
  action stutter = all { keepRoute, rows' = rows, real' = real, sent' = sent, stage' = stage }
  action step = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    any { read(s), note(s), send(s), stop(s), settle(n, how), ask(n), deadline(n), learn(n), stutter }
  }

  val arrived = real.keys().filter(n => real.get(n) == "done")
  val neverTwice = arrived.size() <= 1
  // 返し終えたと記録しているのに、届いた返金が無い、ということが無い。
  val dutyRemains = rows.keys().exists(n => rows.get(n) == "done") implies arrived.size() == 1
  // 頼んだ返金には、必ず試みの行がある。
  val traced = sent.subseteq(rows.keys())

  // 運営が頼み直し、相手がいつか答えるなら、結果の分からない試みは、いつか結果が分かる。
  action askAny = { nondet n = 1.to(LAST).oneOf() all { not(sent.contains(n)), ask(n) } }
  action deadlineAny = { nondet n = 1.to(LAST).oneOf() deadline(n) }
  action settleAny = { nondet n = 1.to(LAST).oneOf() nondet how = Set("done", "failed").oneOf() settle(n, how) }
  action learnAny = { nondet n = 1.to(LAST).oneOf() learn(n) }
  def unknownAt(n: int): bool = rows.keys().contains(n) and rows.get(n) == ""
  temporal everyKnown = 1.to(LAST).forall(n => always(unknownAt(n) implies eventually(not(unknownAt(n)))))
  temporal resolves = (weakFair(askAny, sent) and weakFair(deadlineAny, past) and weakFair(settleAny, real) and weakFair(learnAny, rows)) implies everyKnown

  // 前件に届く例
  // 出来事8：カードへの返金が失敗し、銀行への振込が届く。
  run cardThenBankTest = init.then(read("x")).then(noteBy("x", "card")).then(send("x")).then(settle(1, "failed")).then(learn(1))
    .then(read("x")).then(noteBy("x", "bank")).then(send("x")).then(settle(2, "done")).then(learn(2)).expect(rows.get(2) == "done" and arrived == Set(2) and not(canStart(rows)))
  // BDD-BOOKING-AGREEMENT-038：二つの操作がどちらも読んだ後、一つ目だけが試みを残す。
  run twoOperatorsTest = init.then(read("x")).then(read("y")).then(noteBy("x", "card")).then(noteBy("y", "card")).expect(rows.keys() == Set(1) and stage.get("y") == IDLE)
  // 試みを残した後、頼む前に止まる。同じ番号で頼み直すと、失敗と分かり、次の試みを始められる。
  run stoppedBeforeSendTest = init.then(read("x")).then(noteBy("x", "card")).then(stop("x")).expect(not(canStart(rows)))
    .then(ask(1)).then(settle(1, "failed")).then(learn(1)).expect(canStart(rows))
  // 止まったと見えた操作が、頼み直した後に動き出して、同じ番号で頼む。返金は一度だけ届く。
  run slowSenderTest = init.then(read("x")).then(noteBy("x", "card")).then(ask(1)).then(settle(1, "done")).then(learn(1)).then(send("x")).expect(arrived == Set(1) and not(canStart(rows)))
  // 振込を残した後、頼む前に止まる。締め切りの後に尋ねてできなかったと分かり、止まっていた操作が動き出しても、銀行が断る。
  run lateTransferTest = init.then(read("x")).then(noteBy("x", "bank")).then(learn(1)).fail()
  run closedTransferTest = init.then(read("x")).then(noteBy("x", "bank")).then(deadline(1)).then(learn(1)).then(send("x")).expect(canStart(rows) and sent == Set())
}
