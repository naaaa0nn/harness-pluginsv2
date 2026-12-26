// 返金の失敗と、結果の遅れと、二つの操作が重なったとき、決まりを一つずつ外すと何が起きるか（直す前）。
// 状態と性質は「返金のやり直し.qnt」と同じである。違うのは、外した決まりごとの step だけである。
//
//   step 名            外した決まり                                              違反する性質
//   stepAsRead         試みを残す時に、もう一度確かめる（永続化「返すお金を二度返さない」）  neverTwice
//   stepRetryUnknown   結果が分からない間は、別の返し方を始めない（将来の義務）            neverTwice
//   stepSendFirst      試みの行を、頼む前に残す（永続化「返すお金を二度返さない」）         traced、neverTwice
//   stepNoticeOnly     結果の分からない試みは、頼まれているかを相手に尋ねる（同上）          neverStuckByNotice
//
//   quint verify "返金のやり直し_直す前.qnt" --backend=tlc --step stepAsRead --invariant neverTwice   （ほかも同じ形で動かす）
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

  // 相手に尋ねず、知らせだけを待つとき。
  val neverStuckByNotice = rows.keys().forall(n => rows.get(n) == "" implies
    stage.get("x").no == n or stage.get("y").no == n or sent.contains(n))
  action stepNoticeOnly = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    any { read(s), note(s), send(s), stop(s), settle(n, how), all { real.keys().contains(n), learn(n) }, stutter }
  }
  action rest(s: str, n: int, how: str): bool = any { read(s), stop(s), settle(n, how), learn(n), stutter }
  action noteAsRead(s: str): bool = all {
    stage.get(s).at == "read", nextNo(rows) <= LAST, rows' = rows.put(nextNo(rows), ""), stage' = stage.set(s, { at: "noted", no: nextNo(rows) }), real' = real, sent' = sent,
  }
  action stepAsRead = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    any { rest(s, n, how), noteAsRead(s), send(s) }
  }
  // 結果を待たずに、失敗したとみなして次を始める。
  action stepRetryUnknown = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    any {
      rest(s, n, how), note(s), send(s),
      all { rows.keys().contains(n), rows.get(n) == "", rows' = rows.set(n, "failed"), real' = real, sent' = sent, stage' = stage },
    }
  }
  // 頼んでから、試みの行を残す。
  action stepSendFirst = {
    nondet s = SLOTS.oneOf()
    nondet n = 1.to(LAST).oneOf()
    nondet how = Set("done", "failed").oneOf()
    val no = stage.get(s).no
    any {
      rest(s, n, how),
      all { stage.get(s).at == "read", not(sent.contains(sent.size() + 1)), sent.size() < LAST, sent' = sent.union(Set(sent.size() + 1)),
            stage' = stage.set(s, { at: "sent", no: sent.size() + 1 }), rows' = rows, real' = real },
      all { stage.get(s).at == "sent", rows' = rows.put(no, ""), stage' = stage.set(s, IDLE), real' = real, sent' = sent },
    }
  }
}
