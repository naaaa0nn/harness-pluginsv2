// 返金の失敗と、結果の遅れと、二つの操作が重なったとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「返金のやり直し.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module refund_once_before {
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
  // 結果の分からない試みを、同じ番号で頼み直す。
  def canAsk(n: int): bool = rows.keys().contains(n) and rows.get(n) == ""
  action ask(n: int): bool = all { canAsk(n), sent' = sent.union(Set(n)), rows' = rows, real' = real, stage' = stage }
  // 結果の知らせが届く。
  action learn(n: int): bool = all {
    canAsk(n), real.keys().contains(n), rows' = rows.set(n, real.get(n)), real' = real, sent' = sent, stage' = stage,
  }
  action stutter = all { rows' = rows, real' = real, sent' = sent, stage' = stage }
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    any { read(s), note(s), send(s), stop(s), settle(n, how), ask(n), learn(n), stutter }
  }

  val arrived = real.keys().filter(n => real.get(n) == "done")
  val neverTwice = arrived.size() <= 1
  // 返し終えたと記録しているのに、届いた返金が無い、ということが無い。
  val dutyRemains = rows.keys().exists(n => rows.get(n) == "done") implies arrived.size() == 1
  // 頼んだ返金には、必ず試みの行がある。
  val traced = sent.subseteq(rows.keys())

  // 運営が頼み直し、相手がいつか答えるなら、結果の分からない試みは、いつか結果が分かる。
  action askAny = { nondet n = 1.to(LAST).oneOf() all { not(sent.contains(n)), ask(n) } }
  action settleAny = { nondet n = 1.to(LAST).oneOf() nondet how = Set("done", "failed").oneOf() settle(n, how) }
  action learnAny = { nondet n = 1.to(LAST).oneOf() learn(n) }
  def unknownAt(n: int): bool = rows.keys().contains(n) and rows.get(n) == ""
  temporal everyKnown = 1.to(LAST).forall(n => always(unknownAt(n) implies eventually(not(unknownAt(n)))))
  temporal resolves = (weakFair(askAny, sent) and weakFair(settleAny, real) and weakFair(learnAny, rows)) implies everyKnown

  action rest(s: str, n: int, how: str): bool = any { read(s), stop(s), settle(n, how), learn(n), stutter }
  // 試みの行を残す時に、待つ試みが無いかを確かめ直さない。
  action noteAsRead(s: str): bool = all {
    stage.get(s).at == "read", nextNo(rows) <= LAST, rows' = rows.put(nextNo(rows), ""), stage' = stage.set(s, { at: "noted", no: nextNo(rows) }), real' = real, sent' = sent,
  }
  action stepAsRead = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    any { rest(s, n, how), noteAsRead(s), send(s), ask(n) }
  }
  action closeAs(n: int, how: str): bool = all { canAsk(n), rows' = rows.set(n, how), real' = real, sent' = sent, stage' = stage }
  // 結果を待たずに、失敗したとみなす。
  action stepRetryUnknown = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    any { rest(s, n, how), note(s), send(s), ask(n), closeAs(n, "failed") }
  }
  // 結果を待たずに、返し終えたとみなす。
  action stepAssumeDone = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    any { rest(s, n, how), note(s), send(s), ask(n), closeAs(n, "done") }
  }
  // 相手に尋ね、まだ頼まれていなければ、失敗したとみなす。同じ番号では頼み直さない。
  action stepCloseUnrequested = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    any { rest(s, n, how), note(s), send(s), all { not(sent.contains(n)), closeAs(n, "failed") } }
  }
  // 頼み直さず、結果の知らせだけを待つ。
  temporal resolvesByNotice = (weakFair(settleAny, real) and weakFair(learnAny, rows)) implies everyKnown
  action stepNoticeOnly = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    any { rest(s, n, how), note(s), send(s) }
  }
  // 頼んでから、試みの行を残す。
  action sendFirst(s: str): bool = all {
    stage.get(s).at == "read", not(sent.contains(sent.size() + 1)), sent.size() < LAST, sent' = sent.union(Set(sent.size() + 1)),
    stage' = stage.set(s, { at: "sent", no: sent.size() + 1 }), rows' = rows, real' = real,
  }
  action noteAfter(s: str): bool = all { stage.get(s).at == "sent", rows' = rows.put(stage.get(s).no, ""), stage' = stage.set(s, IDLE), real' = real, sent' = sent }
  action stepSendFirst = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    any { rest(s, n, how), sendFirst(s), noteAfter(s), ask(n) }
  }
}
