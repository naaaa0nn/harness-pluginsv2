// 超えた一回分をだれが負うかの決定が重なっても、持ち主に伝えた扱いが後から変わらないか（直した後）。
// 確かめる決まりと、性質の名前：
//   入場の精算の永続化 BDD-ADMISSION-SETTLEMENT-010「扱いが未確定であること」が変われば「拒否」       toldOnce、outcomeStays
//   入場の精算の業務知識 遷移制約（持ち主が負うから移るのは、異議で主催者が負うへだけ）             toldOnce、outcomeStays
//   入場の精算の永続化 BDD-ADMISSION-SETTLEMENT-034「異議に、まだ答えていないこと」が変われば「拒否」     answeredOnce、dateDecides
//   入場の精算の永続化「持ち主に請求するには、その日の全入場記録がそろっていることが必要である」     chargedOnlyWhenComplete
//   入場の精算の業務知識「持ち主が負うと決める」                                                     chargedOnlyWhenProvable
//
// どの処理も、「調べている」と読む一歩と、確定する一歩に分けた。間に、ほかの処理が先に確定できる。
// どの処理も、扱いがまだ決まっていないことを、確定の時点でも確かめる。
//
// 捨てたもの：回数、時刻、代金の額。超えた入場は一件で、その日はもう締めてある。異議も一件である。
// 記録がそろって締めた場合と、期限にそろわずに締めた場合の両方を試す。
//
//   quint verify "だれが負うかの決定の重なり.qnt" --backend=tlc --invariants toldOnce outcomeStays answeredOnce dateDecides chargedOnlyWhenComplete chargedOnlyWhenProvable → 違反なし
//   quint test "だれが負うかの決定の重なり.qnt" → 重なりが起きる例
module who_bears {
  // 決める処理。榊の決定は、二度送られることがある。
  pure val DECISIONS: str -> str = Map("榊の決定" -> "holder", "榊の決定の二度目" -> "holder", "期限の片付け" -> "organizer")
  // 異議の扱いを決める処理。答えないまま14日を過ぎれば、異議は通ったものとする。
  pure val ANSWERS: str -> str = Map("榊が維持する" -> "upheld", "榊が認める" -> "accepted", "14日を過ぎた" -> "accepted")

  var complete: bool           // 記録がそろって締めた。途中で変わらない
  var provable: bool           // 持ち主が負うと示せる。後から集まった事実で、示せるようになることがある
  var outcome: str             // "none"（調べている）、"holder"（持ち主が負う）、"organizer"（主催者が負う）
  var reading: Set[str]        // 「調べている」と読み終えて、まだ確定していない処理
  var objection: str           // "none"（異議が無い）、"open"（まだ答えていない）、"upheld"（請求を維持した）、"accepted"（異議が通った）
  var answering: Set[str]      // 「まだ答えていない」と読み終えて、まだ確定していない、異議の処理
  var overdue: bool            // 14日目が終わった。確定の処理は、まだのことがある
  var lateAnswer: bool         // 14日目が終わった後に、榊の答えが確定した（検査のためだけに持つ）
  var told: List[str]          // 持ち主に伝えた扱い（検査のためだけに持つ）
  var answers: List[str]       // 異議について持ち主に伝えた答え（検査のためだけに持つ）

  action init = {
    nondet c = Set(true, false).oneOf()
    nondet v = Set(true, false).oneOf()
    initWith(c, v)
  }
  action initWith(c: bool, v: bool): bool = all {
    complete' = c, provable' = v, outcome' = "none", reading' = Set(), objection' = "none", answering' = Set(), overdue' = false, lateAnswer' = false, told' = [], answers' = [],
  }
  action keepWorld = all { complete' = complete, provable' = provable }
  // 判定に使える事実が後から集まり、持ち主が負うと示せるようになる。
  action findProof = all {
    not(provable), provable' = true, complete' = complete,
    outcome' = outcome, reading' = reading, objection' = objection, answering' = answering, overdue' = overdue, lateAnswer' = lateAnswer, told' = told, answers' = answers,
  }

  action read(d: str): bool = all {
    outcome == "none", not(reading.contains(d)), reading' = reading.union(Set(d)),
    keepWorld, outcome' = outcome, objection' = objection, answering' = answering, overdue' = overdue, lateAnswer' = lateAnswer, told' = told, answers' = answers,
  }
  // 扱いがまだ決まっていなければ決め、持ち主に伝える。もう決まっていれば拒む。
  // 持ち主が負うと決めるのは、記録がそろい、そう示せるときだけである。
  action commit(d: str): bool = {
    val wanted = DECISIONS.get(d)
    val allowed = outcome == "none" and (wanted == "holder" implies complete and provable)
    all {
      reading.contains(d), reading' = reading.exclude(Set(d)), keepWorld, objection' = objection, answering' = answering, overdue' = overdue, lateAnswer' = lateAnswer, answers' = answers,
      outcome' = if (allowed) wanted else outcome, told' = if (allowed) told.append(wanted) else told,
    }
  }

  action object = all {
    outcome == "holder", objection == "none", objection' = "open",
    keepWorld, outcome' = outcome, reading' = reading, answering' = answering, overdue' = overdue, lateAnswer' = lateAnswer, told' = told, answers' = answers,
  }
  action readObjection(a: str): bool = all {
    objection == "open", not(answering.contains(a)), overdue == (a == "14日を過ぎた"), answering' = answering.union(Set(a)), overdue' = overdue, lateAnswer' = lateAnswer,
    keepWorld, outcome' = outcome, reading' = reading, objection' = objection, told' = told, answers' = answers,
  }
  // 異議が通れば、主催者が負う。確定の時点でも、まだ答えていないときだけ確定する。榊の答えは、14日目が終わっていれば、期限の処理がまだでも確定しない。
  action commitAnswer(a: str): bool = {
    val open = objection == "open" and (a != "14日を過ぎた" implies not(overdue))
    all {
      answering.contains(a), answering' = answering.exclude(Set(a)), overdue' = overdue,
      lateAnswer' = (lateAnswer or (open and overdue and a != "14日を過ぎた")), keepWorld, reading' = reading, told' = told,
      objection' = if (open) ANSWERS.get(a) else objection, answers' = if (open) answers.append(ANSWERS.get(a)) else answers,
      outcome' = if (open and ANSWERS.get(a) == "accepted") "organizer" else outcome,
    }
  }
  // 14日目が終わる。
  action passDay = all {
    objection != "none", not(overdue), overdue' = true, lateAnswer' = lateAnswer,
    keepWorld, outcome' = outcome, reading' = reading, objection' = objection, answering' = answering, told' = told, answers' = answers,
  }
  action stutter = all { keepWorld, outcome' = outcome, reading' = reading, objection' = objection, answering' = answering, overdue' = overdue, lateAnswer' = lateAnswer, told' = told, answers' = answers }

  action step = {
    nondet d = DECISIONS.keys().oneOf()
    nondet a = ANSWERS.keys().oneOf()
    any { read(d), commit(d), findProof, object, readObjection(a), commitAnswer(a), passDay, stutter }
  }

  val toldOnce = told.length() <= 1
  // 伝えた扱いのまま変わらない。変わるのは、異議で持ち主が負うから主催者が負うになるときだけである。
  val outcomeStays = told.length() > 0 implies outcome == (if (answers.select(a => a == "accepted").length() > 0) "organizer" else told[0])
  // 14日目が終わった後に、榊の答えで決まることは無い。
  val dateDecides = not(lateAnswer)
  val answeredOnce = answers.length() <= 1
  val chargedOnlyWhenComplete = told.select(r => r == "holder").length() > 0 implies complete
  val chargedOnlyWhenProvable = told.select(r => r == "holder").length() > 0 implies provable

  // 重なりが起きる例
  // BDD-ADMISSION-SETTLEMENT-010：榊の決定が「調べている」と読んだ後に、期限の片付けが先に確定する。
  run organizerFirstTest =
    initWith(true, true).then(read("榊の決定")).then(read("期限の片付け")).then(commit("期限の片付け")).then(commit("榊の決定"))
      .expect(outcome == "organizer" and told == ["organizer"])
  // 逆に、榊の決定が先に確定すれば、片付けが拒まれる。
  run holderFirstTest =
    initWith(true, true).then(read("榊の決定")).then(read("期限の片付け")).then(commit("榊の決定")).then(commit("期限の片付け"))
      .expect(outcome == "holder" and told == ["holder"])
  // 榊の決定が二度送られても、請求は一度である。
  run decidedTwiceTest =
    initWith(true, true).then(read("榊の決定")).then(read("榊の決定の二度目")).then(commit("榊の決定")).then(commit("榊の決定の二度目"))
      .expect(told == ["holder"])
  // 主催者が負うと決めた後に、示せる事実が見つかっても、請求は始められない。
  run proofAfterDecidedTest =
    initWith(true, false).then(read("期限の片付け")).then(commit("期限の片付け")).then(findProof).then(read("榊の決定")).fail()
  // 異議が通れば、主催者が負う。
  run appealTest =
    initWith(true, true).then(read("榊の決定")).then(commit("榊の決定")).then(object).then(readObjection("榊が認める")).then(commitAnswer("榊が認める"))
      .expect(outcome == "organizer" and answers == ["accepted"])
  // BDD-ADMISSION-SETTLEMENT-034：榊が維持すると読んだ後に14日目が終わる。期限の処理がまだでも、榊の答えは拒まれ、異議が通る。
  run overdueFirstTest =
    initWith(true, true).then(read("榊の決定")).then(commit("榊の決定")).then(object).then(readObjection("榊が維持する")).then(passDay)
      .then(commitAnswer("榊が維持する")).expect(objection == "open" and answers == []).then(readObjection("14日を過ぎた")).then(commitAnswer("14日を過ぎた")).expect(outcome == "organizer" and answers == ["accepted"])
  // 14日目が終わる前に榊の答えが確定すれば、その後も変わらない。
  run answerFirstTest =
    initWith(true, true).then(read("榊の決定")).then(commit("榊の決定")).then(object).then(readObjection("榊が維持する"))
      .then(commitAnswer("榊が維持する")).then(passDay).expect(outcome == "holder" and answers == ["upheld"])
  // そろわずに締めた日の入場は、請求できないが、主催者が負うと片付けられる。
  run incompleteDayTest =
    initWith(false, true).then(read("榊の決定")).then(commit("榊の決定")).expect(outcome == "none")
      .then(read("期限の片付け")).then(commit("期限の片付け")).expect(outcome == "organizer")
}
