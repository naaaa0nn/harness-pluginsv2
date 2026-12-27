// 30日で認めたことにする処理が、遅れても、二度動いても、途中で止まっても、決定と振込の手配と重なって、認める額を誤らないか。
// 性質と、もとになる決まり：
//   approvedIsDue    [30日で認める条件](../題材の説明.md#立替)。確定する時の返すべき金額を認める。0円なら、認めた記録を足さない
//   allApproved      [30日で認める条件](../題材の説明.md#立替)、[朝の処理の中断](../全体.md#朝の処理と期限の知らせ)。最後の起動が終われば、30日たった立替は、どれも認めてある
//   onceEach         [同じ操作の送り直し](../題材の説明.md#立替)。同じ金額を続けて二度は認めない
//   noOverArrange    [手配できる額と件数](../題材の説明.md#立替)。記録する手配は、その時に返すべき残りを超えない
//
// 処理は、立替ごとに一つのトランザクションで進む。起動は二つまで重なる。どこで止まっても、次の起動が残りを続ける。
// 立替は二件で、どちらも30日たっている。申し出の額は3。払い元は、一件につき一回まで変わる。私用分は1か3（全額）に、一度だけ決まる。
// 捨てたもの：日付（業務の側の検証で調べる）、口座の明細、復元。
//
//   quint verify "三十日の処理と決定と手配の重なり.qnt" --backend=tlc --invariants approvedIsDue allApproved onceEach noOverArrange → 違反なし
//   quint test "三十日の処理と決定と手配の重なり.qnt" → 重なりが起きる例
module thirty_day_job {
  // どの仕組みを当てるか。
  //   rereads    事業者の行をロックした後に、払い元、私用分、認めた金額を読み直す
  //   compares   認めた金額と同じなら、記録を足さない
  //   approves   30日の後の決定は、同じトランザクションで認めた記録を足す
  //   resumes    止まった起動の残りを、次の起動が続ける
  type Design = { rereads: bool, compares: bool, approves: bool, resumes: bool }
  pure val ALL: Design = { rereads: true, compares: true, approves: true, resumes: true }
  pure val CLAIMS: Set[int] = Set(1, 2)
  pure val RUNS: Set[int] = Set(1, 2)
  // approved は、いちばん後に認めた金額で、0 はまだ無い。twice は、同じ金額を続けて二度認めた（検査のためだけに持つ）。
  // pending は、結果を待つ手配の金額。out は、口座から出た金額
  type Claim = { payer: str, private: int, turns: int, approved: int, twice: bool, pending: int, out: int }
  // 起動。todo は、まだ見ていない立替。at は、読み終えて確定していない立替（0 は無い）。read は、読んだ時の金額と、認めた金額
  type Run = { state: str, todo: Set[int], at: int, due: int, last: int }
  var claims: int -> Claim
  var runs: int -> Run
  var screen: int -> int        // 手配の画面に出ている残り。0 は、開いていない
  var wrongAmount: bool         // 返すべき金額と違う額を認めた（検査のためだけに持つ）
  var overArranged: bool        // 返すべき残りを超える手配を記録した（検査のためだけに持つ）

  pure def due(c: Claim): int = if (c.payer == "business") 0 else 3 - (if (c.private < 0) 0 else c.private)
  pure def add(c: Claim, n: int): Claim = { ...c, approved: n, twice: c.twice or c.approved == n }
  pure val BLANK: Claim = { payer: "unknown", private: -1, turns: 0, approved: 0, twice: false, pending: 0, out: 0 }
  action init = all {
    claims' = CLAIMS.mapBy(_ => BLANK), runs' = RUNS.mapBy(_ => { state: "まだ", todo: Set(), at: 0, due: 0, last: 0 }), screen' = CLAIMS.mapBy(_ => 0),
    wrongAmount' = false, overArranged' = false,
  }
  action keepFlags = all { wrongAmount' = wrongAmount, overArranged' = overArranged }
  action launch(n: int): bool = all {
    runs.get(n).state == "まだ", runs' = runs.set(n, { state: "動いている", todo: CLAIMS, at: 0, due: 0, last: 0 }), claims' = claims, screen' = screen, keepFlags,
  }
  action read(n: int, i: int): bool = {
    val r = runs.get(n)
    all {
      r.state == "動いている", r.at == 0, r.todo.contains(i),
      runs' = runs.set(n, { ...r, at: i, todo: r.todo.exclude(Set(i)), due: due(claims.get(i)), last: claims.get(i).approved }), claims' = claims, screen' = screen, keepFlags,
    }
  }
  // 一件を確定する。
  action approve(d: Design, n: int): bool = {
    val r = runs.get(n)
    val c = claims.get(r.at)
    val amount = if (d.rereads) due(c) else r.due
    val adds = amount > 0 and (not(d.compares) or amount != (if (d.rereads) c.approved else r.last))
    all {
      r.state == "動いている", r.at > 0,
      claims' = if (adds) claims.set(r.at, add(c, amount)) else claims,
      runs' = runs.set(n, { ...r, at: 0, state: if (r.todo == Set()) "終わった" else "動いている" }), screen' = screen,
      wrongAmount' = (wrongAmount or (adds and amount != due(c))), overArranged' = overArranged,
    }
  }
  // 途中で止まる。確定していない一件は、何も残らない。続けないなら、終わったものとして扱われる。
  action stop(d: Design, n: int): bool = all {
    runs.get(n).state == "動いている", runs' = runs.set(n, { state: if (d.resumes) "まだ" else "終わった", todo: Set(), at: 0, due: 0, last: 0 }),
    claims' = claims, screen' = screen, keepFlags,
  }
  // 払い元の答えか、私用分の決定。どちらも、同じ行をロックし、一つずつ確定する。
  action decided(d: Design, i: int, c: Claim): bool = {
    val adds = d.approves and due(c) > 0 and due(c) != c.approved
    all {
      claims' = claims.set(i, if (adds) add(c, due(c)) else c), runs' = runs, screen' = screen, keepFlags,
    }
  }
  action answer(d: Design, i: int, p: str): bool = {
    val c = claims.get(i)
    all { c.payer != p, c.turns < 1, decided(d, i, { ...c, payer: p, turns: c.turns + 1 }) }
  }
  action decidePrivate(d: Design, i: int, n: int): bool = all { claims.get(i).private < 0, decided(d, i, { ...claims.get(i), private: n }) }
  action open(i: int): bool = {
    val c = claims.get(i)
    val rest = due(c) - c.out
    all { screen.get(i) == 0, c.approved == due(c), rest > 0, c.pending == 0, screen' = screen.set(i, rest), claims' = claims, runs' = runs, keepFlags }
  }
  action arrange(d: Design, i: int): bool = {
    val c = claims.get(i)
    val rest = due(c) - c.out
    val ok = if (d.rereads) c.pending == 0 and rest == screen.get(i) and c.approved == due(c) else true
    all {
      screen.get(i) > 0, screen' = screen.set(i, 0), runs' = runs,
      claims' = if (ok) claims.set(i, { ...c, pending: screen.get(i) }) else claims,
      overArranged' = (overArranged or (ok and screen.get(i) > rest)), wrongAmount' = wrongAmount,
    }
  }
  action paid(i: int): bool = {
    val c = claims.get(i)
    all { c.pending > 0, claims' = claims.set(i, { ...c, pending: 0, out: c.out + c.pending }), runs' = runs, screen' = screen, keepFlags }
  }
  action stutter = all { claims' = claims, runs' = runs, screen' = screen, keepFlags }
  action stepBy(d: Design): bool = {
    nondet n = RUNS.oneOf()
    nondet i = CLAIMS.oneOf()
    any {
      launch(n), read(n, i), approve(d, n), stop(d, n), { nondet p = Set("own", "business", "unknown").oneOf() answer(d, i, p) },
      { nondet x = Set(1, 3).oneOf() decidePrivate(d, i, x) }, open(i), arrange(d, i), paid(i), stutter,
    }
  }

  action step = stepBy(ALL)
  val approvedIsDue = not(wrongAmount)
  val allApproved = RUNS.exists(n => runs.get(n).state == "終わった") implies CLAIMS.forall(i => due(claims.get(i)) > 0 implies claims.get(i).approved == due(claims.get(i)))
  val onceEach = CLAIMS.forall(i => not(claims.get(i).twice))
  val noOverArrange = not(overArranged)

  // 読んだ後に「事業のお金」と決まる。認めない。
  run businessAfterReadTest = init.then(launch(1)).then(read(1, 1)).then(answer(ALL, 1, "business")).then(approve(ALL, 1)).expect(claims.get(1).approved == 0)
  // 一件目の後で止まり、次の起動が残りを続ける。
  run stoppedTest = init.then(launch(1)).then(read(1, 1)).then(approve(ALL, 1)).then(stop(ALL, 1)).then(launch(1)).then(read(1, 1)).then(approve(ALL, 1)).then(read(1, 2)).then(approve(ALL, 1))
    .expect(claims.get(1).approved == 3 and claims.get(2).approved == 3 and runs.get(1).state == "終わった")
  // 認めた後に手配の画面を開き、その間に私用分が決まる。手配を拒む。
  run privateWhileArrangingTest = init.then(launch(1)).then(read(1, 1)).then(approve(ALL, 1)).then(open(1)).then(decidePrivate(ALL, 1, 1)).then(arrange(ALL, 1))
    .expect(claims.get(1).pending == 0 and claims.get(1).approved == 2)
}
