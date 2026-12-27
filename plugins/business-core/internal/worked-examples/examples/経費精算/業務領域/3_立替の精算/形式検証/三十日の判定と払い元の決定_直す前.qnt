// 30日たったと判定する間に、払い元か、仕事に必要な額が決まっても、認める金額と日を取り違えないか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「三十日の判定と払い元の決定.qnt」にある。
//
//   quint verify "三十日の判定と払い元の決定_直す前.qnt" --backend=tlc --step=stepJudgeStale --invariants approvedIsDue
//     → 違反。判定する間に「事業のお金」と決まったのに、申し出の額を認めたことにした。
//   quint verify "三十日の判定と払い元の決定_直す前.qnt" --backend=tlc --step=stepApproveStale --invariants approvedIsDue
//     → 違反。認める間に私用分が決まったのに、前の金額を認めた。
//   quint verify "三十日の判定と払い元の決定_直す前.qnt" --backend=tlc --step=stepDecisionOnly --invariants judgedIsApproved
//     → 違反。判定が終わった後に金額が変わり、新しい金額が認められないまま残った。
//   quint verify "三十日の判定と払い元の決定_直す前.qnt" --backend=tlc --step=stepIgnoresPrivate --invariants approvedIsDue
//     → 違反。1が私用だと決まっているのに、申し出の3を認めたことにした。
//   quint verify "三十日の判定と払い元の決定_直す前.qnt" --backend=tlc --step=stepDayAfter --invariants approvedIsDue rightDay judgedIsApproved
//     → 違反なし。判定が一日遅れても、金額と日付は変わらない。遅れるのは、相良に示す時である。
module thirty_days_before {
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

  // 判定が、読んだ時の金額のまま認める。
  action stepJudgeStale = stepBy({ ...ALL, judgeFresh: false })
  // 槙野が、見た金額のまま認める。
  action stepApproveStale = stepBy({ ...ALL, approveFresh: false })
  // 30日の後の決定は、金額だけを変える。
  action stepDecisionOnly = stepBy({ ...ALL, decisionApproves: false })
  // 払い元が決まらない間は、決まっている私用分も除かない。
  action stepIgnoresPrivate = stepBy({ ...ALL, takesPrivate: false })
  // 30日たった日を、まだ過ぎていないとする。
  action stepDayAfter = stepBy({ ...ALL, includesDay: false })
  action step = stepJudgeStale
  val approvedIsDue = not(wrongAmount)
  val rightDay = not(wrongDate)
  val judgedIsApproved = (judged and due(f) > 0) implies approved == due(f)
  // 30日たった日の判定が、その日のうちに始められる。
  val startsOnTheDay = f.day == LIMIT implies passed(ALL, f.day)
}
