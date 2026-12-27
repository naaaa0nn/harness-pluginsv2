// 30日たったと判定する間に、払い元か、仕事に必要な額が決まっても、認める金額と日を取り違えないか。
// 確かめる決まりと、性質の名前：
//   業務知識「30日たったら、認めたことにする」 その日の返すべき金額を認める                approvedIsDue、noZeroApproval
//   業務知識「30日たったら、認めたことにする」 30日たった日か、金額が変わった日に認める      rightDay
//   業務知識「将来の義務」 判定が終われば、返すべき金額は認めてある                          judgedIsApproved
//
// 判定も、槙野が認めることも、読む一歩と確定する一歩に分けた。判定は、遅れることも、二度動くこともある。
// 日は、申請した日を0とし、2を「30日たった日」とした。2になった日を含む。2より前の日と、過ぎた日を一日ずつ置いた。
// 申請した額は3、私用分は0、1、3のどれかである。私用分の3は、全額が私用だったことを表す。
// 捨てたもの：振込、返した後に決まらない状態へ戻ること（「振込の結果と払い元の答え.qnt」で調べる）。払い元の答えは三回まで変わる。
//
//   quint verify "三十日の判定と払い元の決定.qnt" --backend=tlc --invariants approvedIsDue rightDay judgedIsApproved → 違反なし
//   quint test "三十日の判定と払い元の決定.qnt" → 重なりが起きる例
module thirty_days {
  // どの決まりを当てるか。
  //   judgeFresh     判定を確定する時点の事実で、金額を求め直す
  //   approveFresh   槙野が認める時、確定する時点の金額が、見た金額と同じ時だけ認める
  //   decisionApproves 30日たった後に金額が変われば、変えた決定と同じ時に認める
  //   takesPrivate   払い元が決まらなくても、決まっている私用分は除く
  //   includesDay    30日たった日を、過ぎたものとして数える
  type Rule = { judgeFresh: bool, approveFresh: bool, decisionApproves: bool, takesPrivate: bool, includesDay: bool }
  pure val ALL: Rule = { judgeFresh: true, approveFresh: true, decisionApproves: true, takesPrivate: true, includesDay: true }
  pure val CLAIMED = 3
  pure val LIMIT = 2
  pure val OPEN = -1            // 私用分が決まっていない。返すべき金額が決まらない時も、この値で表す
  type Facts = { payer: str, private: int, day: int }
  type Seen = { on: bool, due: int }
  var f: Facts
  var approved: int             // いちばん後に認めた金額。0 は、まだ無い
  var judging: Seen
  var owner: Seen
  var answers: int              // 払い元の答えが変わった回数（探索の上限のためだけに持つ）
  var since: int                // いまの返すべき金額になった日（検査のためだけに持つ）
  var judged: bool              // 30日たった後に、判定が一度は終わった（検査のためだけに持つ）
  var wrongAmount: bool         // 返すべき金額と違う額を認めた（検査のためだけに持つ）
  var wrongDate: bool           // 認めた日が違う（検査のためだけに持つ）

  // 正しい答え。業務知識の「返すべき金額」の表を、そのまま写した。
  pure def due(x: Facts): int =
    if (x.payer == "business") 0
    else if (x.payer == "own" and x.private != OPEN) CLAIMED - x.private
    else if (x.day >= LIMIT) CLAIMED - (if (x.private == OPEN) 0 else x.private)
    else OPEN
  // アプリが求める金額。
  pure def shown(r: Rule, x: Facts): int =
    if (r.takesPrivate or x.payer == "own") due(x) else if (due(x) > 0 or (due(x) == 0 and x.payer != "business")) CLAIMED else due(x)
  pure def passed(r: Rule, d: int): bool = if (r.includesDay) d >= LIMIT else d > LIMIT

  action init = all {
    f' = { payer: "unknown", private: OPEN, day: 0 }, approved' = 0, judging' = { on: false, due: 0 }, owner' = { on: false, due: 0 },
    answers' = 0, since' = 0, judged' = false, wrongAmount' = false, wrongDate' = false,
  }
  // 認めた記録を足す。day は、記録に書く日である。
  action approveIf(cond: bool, amount: int, day: int, x: Facts, from: int): bool = {
    val adds = cond and amount > 0 and amount != approved
    all {
      approved' = if (adds) amount else approved,
      wrongAmount' = (wrongAmount or (adds and amount != due(x))),
      wrongDate' = (wrongDate or (adds and day != (if (from < LIMIT) LIMIT else from))),
    }
  }
  // 払い元の答えか、私用分の決定が確定する。30日たっていれば、変わった金額を、同じ時に認める。
  action decided(r: Rule, x: Facts): bool = {
    val from = if (due(x) != due(f)) x.day else since
    // 金額が変わらずに、まだ認めていなければ、30日たった日の日付で認める。
    val written = if (due(x) != due(f)) x.day else LIMIT
    all {
      f' = x, since' = from, judging' = judging, owner' = owner, judged' = judged,
      approveIf(r.decisionApproves and passed(r, x.day), shown(r, x), written, x, from),
    }
  }
  action answer(r: Rule, p: str): bool = all { p != f.payer, answers < 3, answers' = answers + 1, decided(r, { ...f, payer: p }) }
  action decidePrivate(r: Rule, n: int): bool = all { f.private == OPEN, answers' = answers, decided(r, { ...f, private: n }) }
  action nextDay = all {
    f.day < 3,
    // その日の判定が終わってから、次の日になるとは限らない。
    f' = { ...f, day: f.day + 1 }, since' = if (due({ ...f, day: f.day + 1 }) != due(f)) f.day + 1 else since,
    approved' = approved, judging' = judging, owner' = owner, answers' = answers, judged' = judged, wrongAmount' = wrongAmount, wrongDate' = wrongDate,
  }
  action startJudge(r: Rule): bool = all {
    not(judging.on), passed(r, f.day), judging' = { on: true, due: shown(r, f) },
    f' = f, approved' = approved, owner' = owner, answers' = answers, since' = since, judged' = judged, wrongAmount' = wrongAmount, wrongDate' = wrongDate,
  }
  action judge(r: Rule): bool = all {
    judging.on, judging' = { on: false, due: 0 }, judged' = true, f' = f, owner' = owner, answers' = answers, since' = since,
    // 30日たった日より後に動いても、30日たった日から同じ金額なら、その日の日付で残す。
    approveIf(true, if (r.judgeFresh) shown(r, f) else judging.due, if (since < LIMIT) LIMIT else since, f, since),
  }
  action look(r: Rule): bool = all {
    not(owner.on), due(f) > 0, owner' = { on: true, due: shown(r, f) },
    f' = f, approved' = approved, judging' = judging, answers' = answers, since' = since, judged' = judged, wrongAmount' = wrongAmount, wrongDate' = wrongDate,
  }
  // 槙野が認める。記録に書く日は、認めた日である。
  action approve(r: Rule): bool = {
    val ok = not(r.approveFresh) or shown(r, f) == owner.due
    all {
      owner.on, owner' = { on: false, due: 0 }, f' = f, judging' = judging, answers' = answers, since' = since, judged' = judged,
      approved' = if (ok) owner.due else approved, wrongAmount' = (wrongAmount or (ok and owner.due != due(f))), wrongDate' = wrongDate,
    }
  }
  action stutter = all {
    f' = f, approved' = approved, judging' = judging, owner' = owner, answers' = answers, since' = since, judged' = judged, wrongAmount' = wrongAmount, wrongDate' = wrongDate,
  }
  action stepBy(r: Rule): bool = any {
    { nondet p = Set("own", "business", "unknown").oneOf() answer(r, p) }, { nondet n = Set(0, 1, 3).oneOf() decidePrivate(r, n) },
    nextDay, startJudge(r), judge(r), look(r), approve(r), stutter,
  }

  action step = stepBy(ALL)
  val approvedIsDue = not(wrongAmount)
  val rightDay = not(wrongDate)
  val judgedIsApproved = (judged and due(f) > 0) implies approved == due(f)
  // 30日たった日の判定が、その日のうちに始められる。
  val startsOnTheDay = f.day == LIMIT implies passed(ALL, f.day)

  // 判定する間に「事業のお金」と決まる。認めたことにしない。
  run businessWhileJudgingTest = init.then(nextDay).then(nextDay).then(startJudge(ALL)).then(answer(ALL, "business")).then(judge(ALL)).expect(approved == 0)
  // 私用分だけが決まっている立替は、除いた額を認める。
  run privateKnownTest = init.then(decidePrivate(ALL, 1)).then(nextDay).then(nextDay).then(startJudge(ALL)).then(judge(ALL)).expect(approved == 2)
  // 判定が一日遅れても、金額は同じである。
  run lateJudgeTest = init.then(nextDay).then(nextDay).then(nextDay).then(startJudge(ALL)).then(judge(ALL)).expect(approved == 3 and since == 2)
  // 判定が遅れる間に、30日の後の決定が先に確定する。決定が認め、判定は何も足さない。
  run decidedFirstTest = init.then(nextDay).then(nextDay).then(startJudge(ALL)).then(decidePrivate(ALL, 1)).expect(approved == 2).then(judge(ALL)).expect(approved == 2)
}
