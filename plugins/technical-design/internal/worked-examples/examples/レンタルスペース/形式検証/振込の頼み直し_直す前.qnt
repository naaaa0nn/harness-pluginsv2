// 振込の頼み直しの手順から、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「振込の頼み直し.qnt」と同じである。stepAsAgreed は今の手順のままで、ほかは条件を一つずつ外した形である。
module payout_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = stepOf(CHOSEN)

  val paidOnce = taken.exclude(back).size() <= 1

  // 締め切りの前に聞いた「受け付けていない」という答えで、頼み直す。
  action stepAskAtOnce = stepOf({ ...CHOSEN, waits: false })
  // 前提を外す。締め切りを過ぎた頼みを、銀行が受け付ける。
  action stepLateAccepted = stepOf({ ...CHOSEN, refusesLate: false })
}
