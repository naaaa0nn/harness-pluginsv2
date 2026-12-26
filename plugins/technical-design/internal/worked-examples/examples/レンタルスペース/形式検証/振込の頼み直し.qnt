// 振込の結果が分からないとき、いつ頼み直せば、遅れて動き出した処理が前の回を送っても、二度入金しないか。
// 性質と、もとになる業務の決まり：
//   paidOnce   貸す人への精算の業務知識 状態不変条件4「一枚の支払明細で、戻っていない振込は高々一件である」
//
// 場面：一枚の支払明細を振り込む。頼む前に何回目かを残し、送るのは回ごとに一度だけである。
// 失敗：残した後、送る前に止まり、いつ動き出すか分からない。送った頼みが届かない。入金された後に戻る。
// 捨てたもの：金額、口座、複数の支払明細、銀行の答えが遅れること。
//
//   quint verify "振込の頼み直し.qnt" --backend=tlc --step=step --invariants paidOnce → 違反なし。締め切りの後に尋ね、締め切りを過ぎた頼みは銀行が断る
//   quint verify "振込の頼み直し.qnt" --backend=tlc --step=stepAskAtOnce --invariants paidOnce
//     → 違反。締め切りの前に「受け付けていない」と聞いて頼み直すと、止まっていた処理が前の回を送る。
//   quint verify "振込の頼み直し.qnt" --backend=tlc --step=stepLateAccepted --invariants paidOnce
//     → 違反。銀行が、締め切りを過ぎた頼みも受け付ける。
//   quint test "振込の頼み直し.qnt" → 頼み直して入金されるまでの例
module payout {
  type Plan = { waits: bool, refusesLate: bool }
  pure val CHOSEN: Plan = { waits: true, refusesLate: true }
  pure val ROUNDS = 1.to(3)

  var round: int          // 頼むと残した、最後の回。0 は、まだ頼んでいない
  var held: Set[int]      // 残した後、まだ送っていない回
  var taken: Set[int]     // 銀行が受け付けた回
  var back: Set[int]      // 入金されずに戻った回
  var closed: Set[int]    // 振込日の締め切りを過ぎた回
  var failed: Set[int]    // 受け付けられていないか、戻ったと、運営が残した回

  action init = all { round' = 0, held' = Set(), taken' = Set(), back' = Set(), closed' = Set(), failed' = Set() }
  action record = all {
    round < 3, round == 0 or failed.contains(round), round' = round + 1, held' = held.union(Set(round + 1)),
    taken' = taken, back' = back, closed' = closed, failed' = failed,
  }
  // 止まっていた処理が、いつ動き出して送ってもよい。
  action send(p: Plan, r: int): bool = all {
    held.contains(r), held' = held.exclude(Set(r)), taken' = if (p.refusesLate and closed.contains(r)) taken else taken.union(Set(r)),
    round' = round, back' = back, closed' = closed, failed' = failed,
  }
  action lose(r: int): bool = all {
    held.contains(r), held' = held.exclude(Set(r)), round' = round, taken' = taken, back' = back, closed' = closed, failed' = failed,
  }
  action close(r: int): bool = all {
    r <= round, closed' = closed.union(Set(r)), round' = round, held' = held, taken' = taken, back' = back, failed' = failed,
  }
  // 銀行に尋ね、受け付けていないと聞く。
  action hearNone(p: Plan, r: int): bool = all {
    r == round, not(taken.contains(r)), p.waits implies closed.contains(r), failed' = failed.union(Set(r)),
    round' = round, held' = held, taken' = taken, back' = back, closed' = closed,
  }
  action bounce(r: int): bool = all {
    taken.contains(r), back' = back.union(Set(r)), round' = round, held' = held, taken' = taken, closed' = closed, failed' = failed,
  }
  action hearBack(r: int): bool = all {
    back.contains(r), failed' = failed.union(Set(r)), round' = round, held' = held, taken' = taken, back' = back, closed' = closed,
  }
  action stutter = all { round' = round, held' = held, taken' = taken, back' = back, closed' = closed, failed' = failed }
  action stepOf(p: Plan): bool = {
    nondet r = ROUNDS.oneOf()
    any { record, send(p, r), lose(r), close(r), hearNone(p, r), bounce(r), hearBack(r), stutter }
  }
  action step = stepOf(CHOSEN)
  action stepAskAtOnce = stepOf({ ...CHOSEN, waits: false })
  action stepLateAccepted = stepOf({ ...CHOSEN, refusesLate: false })

  val paidOnce = taken.exclude(back).size() <= 1

  run retriedAfterCloseTest =
    init.then(record).then(lose(1)).then(close(1)).then(hearNone(CHOSEN, 1)).then(record).then(send(CHOSEN, 2)).expect(taken == Set(2))
  // 1回目を送る前に止まった処理が、2回目を頼んだ後で動き出す。
  run lateSendRefusedTest =
    init.then(record).then(close(1)).then(hearNone(CHOSEN, 1)).then(record).then(send(CHOSEN, 2)).then(send(CHOSEN, 1)).expect(taken == Set(2))
  run askedTooEarlyTest = init.then(record).then(hearNone(CHOSEN, 1)).fail()
  run bouncedTest = init.then(record).then(send(CHOSEN, 1)).then(bounce(1)).then(hearBack(1)).then(record).then(send(CHOSEN, 2)).expect(paidOnce)
}
