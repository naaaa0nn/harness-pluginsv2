// 超えた一回分をだれが負うかの決定が重なっても、持ち主に伝えた扱いが後から変わらないか（直す前）。
// 状態、数、捨てたもの、性質と決まりの対応は「だれが負うかの決定の重なり.qnt」と同じである。確かめ方だけが違う五つの案を並べる。
//
//   quint run "だれが負うかの決定の重なり_直す前.qnt" --step=stepDecideAsRead --invariant=toldOnce
//     → 違反。どちらも「調べている」と読んだまま確定すると、一人の持ち主に、二つの扱いを伝える（BDD-ADMISSION-SETTLEMENT-010）。
//   quint run "だれが負うかの決定の重なり_直す前.qnt" --step=stepDecideAsRead --invariant=outcomeStays
//     → 違反。一度決めた扱いが、異議によらずに変わる（遷移制約）。
//   quint run "だれが負うかの決定の重なり_直す前.qnt" --step=stepIgnoreMissing --invariant=chargedOnlyWhenComplete
//     → 違反。期限にそろわずに締めた日の入場を、持ち主に請求する。
//   quint run "だれが負うかの決定の重なり_直す前.qnt" --step=stepUnproven --invariant=chargedOnlyWhenProvable
//     → 違反。持ち主が負うと示せるかだけを確かめずに決めると、示せない一回分を請求する。
//   quint run "だれが負うかの決定の重なり_直す前.qnt" --step=stepAnswerAsRead --invariant=answeredOnce
//     → 違反。榊の答えと14日の期限が、どちらも「まだ答えていない」と読んだまま確定すると、一つの異議に二つの答えを伝える（BDD-ADMISSION-SETTLEMENT-034）。
//   quint run "だれが負うかの決定の重なり_直す前.qnt" --step=stepLateAnswer --invariant=dateDecides
//     → 違反。確定の処理がまだだからと榊の答えを受けると、14日目が終わった後に、請求を維持する（BDD-ADMISSION-SETTLEMENT-034）。
module who_bears_before {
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
  // fresh が偽なら、「調べている」と読んだまま確定する。needsComplete が偽なら、記録がそろったかを見ない。
  action commit(d: str, fresh: bool, needsComplete: bool, needsProof: bool): bool = {
    val wanted = DECISIONS.get(d)
    val allowed = and {
      fresh implies outcome == "none",
      wanted == "holder" implies (needsProof implies provable) and (needsComplete implies complete),
    }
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
  // 異議が通れば、主催者が負う。fresh が偽なら、「まだ答えていない」と読んだまま確定する。
  action commitAnswer(a: str, fresh: bool, needsInTime: bool): bool = {
    val open = (fresh implies objection == "open") and (needsInTime and a != "14日を過ぎた" implies not(overdue))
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

  action step = stepDecideAsRead
  action actions(fresh: bool, needsComplete: bool, needsProof: bool, freshAnswer: bool, inTime: bool): bool = {
    nondet d = DECISIONS.keys().oneOf()
    nondet a = ANSWERS.keys().oneOf()
    any { read(d), commit(d, fresh, needsComplete, needsProof), findProof, object, readObjection(a), commitAnswer(a, freshAnswer, inTime), passDay, stutter }
  }
  // 案1：読んだまま確定する。
  action stepDecideAsRead = actions(false, true, true, true, true)
  // 案2：確定の時点の扱いは確かめるが、記録がそろって締めたかを見ない。
  action stepIgnoreMissing = actions(true, false, true, true, true)
  // 案3：確定の時点の扱いと、記録がそろって締めたかは確かめるが、持ち主が負うと示せるかを見ない。
  action stepUnproven = actions(true, true, false, true, true)
  // 案4：異議に、まだ答えていないと読んだまま、何も確かめ直さずに確定する。
  action stepAnswerAsRead = actions(true, true, true, false, false)
  // 案5：異議にまだ答えていないかだけを確かめ、14日目が終わったかを見ない。
  action stepLateAnswer = actions(true, true, true, true, false)

  val toldOnce = told.length() <= 1
  // 伝えた扱いのまま変わらない。変わるのは、異議で持ち主が負うから主催者が負うになるときだけである。
  val outcomeStays = told.length() > 0 implies outcome == (if (answers.select(a => a == "accepted").length() > 0) "organizer" else told[0])
  // 14日目が終わった後に、榊の答えで決まることは無い。
  val dateDecides = not(lateAnswer)
  val answeredOnce = answers.length() <= 1
  val chargedOnlyWhenComplete = told.select(r => r == "holder").length() > 0 implies complete
  val chargedOnlyWhenProvable = told.select(r => r == "holder").length() > 0 implies provable
}
