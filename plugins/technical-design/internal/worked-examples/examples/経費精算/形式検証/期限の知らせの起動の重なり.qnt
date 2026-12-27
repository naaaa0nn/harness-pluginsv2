// 期限の知らせを送る処理が、重なっても、途中で止まっても、送り漏らさないか。
// 性質と、もとになる決まり：
//   noneMissing   [朝9時までの知らせ](../全体.md#朝の処理と期限の知らせ)、[朝の処理の中断](../全体.md#朝の処理と期限の知らせ)。最後の起動が終われば、送るべき知らせは、どれも一度は送ってある
//   noneAfterDone [朝の処理の中断](../全体.md#朝の処理と期限の知らせ)。求められたことが済んだ期限は、済んだと読んだ後には知らせない
//
// 送ることと、送った記録を残すことの間で止まれば、同じ知らせが二通届く。これは許すと決めているので、違反に数えない。
// 知らせは三つある。立替1の7日前、立替1の当日、立替2の当日。立替1と立替2の当日は、同じ日に重なる。
// 起動は四つで、二つまで重なる。四つめは止まらない。起動が一つも動かないことは、別の照合が見つける。
//
//   quint verify "期限の知らせの起動の重なり.qnt" --backend=tlc --invariants noneMissing noneAfterDone → 違反なし
//   quint test "期限の知らせの起動の重なり.qnt" → 重なりが起きる例
module deadline_notices {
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

  action step = stepBy(ALL)
  val noneMissing = (runs.get(4).state == "終わった" and RUNS.forall(r => runs.get(r).state == "終わった")) implies
    NOTICES.forall(n => sent.get(n) > 0 or done.contains(claimOf(n)))
  val noneAfterDone = not(late)
  // 誤った主張。同じ知らせは、一通しか届かない。
  val onlyOne = NOTICES.forall(n => sent.get(n) <= 1)

  // 送った後、記録の前に止まる。次の起動が、もう一度送る。
  run stoppedAfterSendTest = init.then(launch(1)).then(read(ALL, 1)).then(send(ALL, 1)).then(stop(1)).then(launch(2)).then(read(ALL, 2)).expect(records == Set())
  // 済んだ立替は、知らせない。
  run settledTest = init.then(settle(1)).then(settle(2)).then(launch(1)).then(read(ALL, 1)).expect(runs.get(1).at == 0)
}
