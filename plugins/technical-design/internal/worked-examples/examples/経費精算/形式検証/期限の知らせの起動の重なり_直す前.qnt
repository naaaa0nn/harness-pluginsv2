// 期限の知らせを送る処理が、重なっても、途中で止まっても、送り漏らさないか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「期限の知らせの起動の重なり.qnt」にある。
//
//   quint verify "期限の知らせの起動の重なり_直す前.qnt" --backend=tlc --step=stepKeyIsDay --invariants noneMissing
//     → 違反。同じ日に期限が重なった二件目の立替を、送ったものとして飛ばした。
//   quint verify "期限の知らせの起動の重なり_直す前.qnt" --backend=tlc --step=stepRecordFirst --invariants noneMissing
//     → 違反。記録した後、送る前に止まった。次の起動は、送ったものとして飛ばした。
//   quint verify "期限の知らせの起動の重なり_直す前.qnt" --backend=tlc --step=stepNotDone --invariants noneAfterDone
//     → 違反。振込が済んだ立替の期限を知らせた。
module deadline_notices_before {
  // どの仕組みを当てるか。
  //   keyHasClaim   送った記録を、対象の立替でも見分ける。偽なら、日と、7日前か当日かだけで見分ける
  //   sendsFirst    送ってから記録する。偽なら、記録してから送る
  //   looksAtDone   送る前に、求められたことが済んでいないかを読む
  type Design = { keyHasClaim: bool, sendsFirst: bool, looksAtDone: bool }
  pure val ALL: Design = { keyHasClaim: true, sendsFirst: true, looksAtDone: true }
  // 知らせの番号。11 は立替1の7日前、10 は立替1の当日、20 は立替2の当日
  pure val NOTICES: Set[int] = Set(10, 11, 20)
  pure val RUNS: Set[int] = 1.to(4)
  pure def keyOf(d: Design, n: int): int = if (d.keyHasClaim) n else if (n == 11) 11 else 10
  pure def claimOf(n: int): int = if (n == 20) 2 else 1
  // state まだ | 動いている | 終わった。at は、いま送ろうとしている知らせ。step は、読んだ | 送った | 記録した
  type Run = { state: str, todo: Set[int], at: int, step: str }
  var runs: int -> Run
  var records: Set[int]         // 送った記録
  var sent: int -> int          // 実際に送った数。二通までを数える
  var done: Set[int]            // 振込が済んだ立替
  var late: bool                // 済んだ後に始めた送りがある（検査のためだけに持つ）

  action init = all {
    runs' = RUNS.mapBy(_ => { state: "まだ", todo: Set(), at: 0, step: "" }), records' = Set(), sent' = NOTICES.mapBy(_ => 0), done' = Set(), late' = false,
  }
  action launch(r: int): bool = all {
    runs.get(r).state == "まだ", RUNS.filter(q => runs.get(q).state == "動いている").size() < 2, 1.to(r - 1).forall(q => runs.get(q).state != "まだ"),
    runs' = runs.set(r, { state: "動いている", todo: NOTICES, at: 0, step: "" }), records' = records, sent' = sent, done' = done, late' = late,
  }
  // 次の一件を読む。もう送ってあるか、済んでいれば、飛ばす。
  action read(d: Design, r: int): bool = {
    val x = runs.get(r)
    all {
      x.state == "動いている", x.at == 0, x.todo != Set(),
      nondet n = x.todo.oneOf()
      val skip = records.contains(keyOf(d, n)) or (d.looksAtDone and done.contains(claimOf(n)))
      all {
        runs' = runs.set(r, { ...x, todo: x.todo.exclude(Set(n)), at: if (skip) 0 else n, step: if (skip) "" else "読んだ" }),
        late' = (late or (not(skip) and done.contains(claimOf(n)))),
      },
      records' = records, sent' = sent, done' = done,
    }
  }
  action send(d: Design, r: int): bool = {
    val x = runs.get(r)
    all {
      x.at > 0, x.step == (if (d.sendsFirst) "読んだ" else "記録した"), sent' = sent.set(x.at, if (sent.get(x.at) < 2) sent.get(x.at) + 1 else 2),
      runs' = runs.set(r, if (d.sendsFirst) { ...x, step: "送った" } else { ...x, at: 0, step: "" }), records' = records, done' = done, late' = late,
    }
  }
  action record(d: Design, r: int): bool = {
    val x = runs.get(r)
    all {
      x.at > 0, x.step == (if (d.sendsFirst) "送った" else "読んだ"), records' = records.union(Set(keyOf(d, x.at))),
      runs' = runs.set(r, if (d.sendsFirst) { ...x, at: 0, step: "" } else { ...x, step: "記録した" }), sent' = sent, done' = done, late' = late,
    }
  }
  action finish(r: int): bool = all {
    runs.get(r).state == "動いている", runs.get(r).at == 0, runs.get(r).todo == Set(), runs' = runs.set(r, { ...runs.get(r), state: "終わった" }),
    records' = records, sent' = sent, done' = done, late' = late,
  }
  action stop(r: int): bool = all {
    r < 4, runs.get(r).state == "動いている", runs' = runs.set(r, { state: "終わった", todo: Set(), at: 0, step: "" }), records' = records, sent' = sent, done' = done, late' = late,
  }
  action settle(i: int): bool = all { not(done.contains(i)), done' = done.union(Set(i)), runs' = runs, records' = records, sent' = sent, late' = late }
  action stutter = all { runs' = runs, records' = records, sent' = sent, done' = done, late' = late }
  action stepBy(d: Design): bool = {
    nondet r = RUNS.oneOf()
    any { launch(r), read(d, r), send(d, r), record(d, r), finish(r), stop(r), { nondet i = Set(1, 2).oneOf() settle(i) }, stutter }
  }

  // 送った記録を、日と、7日前か当日かだけで見分ける。
  action stepKeyIsDay = stepBy({ ...ALL, keyHasClaim: false })
  // 記録してから送る。
  action stepRecordFirst = stepBy({ ...ALL, sendsFirst: false })
  // 済んだかを読まずに送る。
  action stepNotDone = stepBy({ ...ALL, looksAtDone: false })
  action step = stepKeyIsDay
  val noneMissing = (runs.get(4).state == "終わった" and RUNS.forall(r => runs.get(r).state == "終わった")) implies
    NOTICES.forall(n => sent.get(n) > 0 or done.contains(claimOf(n)))
  val noneAfterDone = not(late)
  // 誤った主張。同じ知らせは、一通しか届かない。
  val onlyOne = NOTICES.forall(n => sent.get(n) <= 1)
}
