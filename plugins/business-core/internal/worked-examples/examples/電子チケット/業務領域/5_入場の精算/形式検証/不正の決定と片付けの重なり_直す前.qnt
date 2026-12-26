// 超えた入場の片付けと、不正の決定が重なっても、持ち主に伝えた扱いが後から変わらないか（直す前）。
// 状態、数、捨てたもの、性質と決まりの対応は「不正の決定と片付けの重なり.qnt」と同じである。確かめ方だけが違う五つの案を並べる。
//
//   quint run "不正の決定と片付けの重なり_直す前.qnt" --step=stepDecideAsRead --invariant=toldOnce
//     → 違反。どちらも「調べている」と読んだまま確定すると、一人の持ち主に、二つの扱いを伝える（BDD-ADMISSION-SETTLEMENT-010）。
//   quint run "不正の決定と片付けの重なり_直す前.qnt" --step=stepDecideAsRead --invariant=reasonStays
//     → 違反。一度決めた理由が、異議によらずに変わる（遷移制約）。
//   quint run "不正の決定と片付けの重なり_直す前.qnt" --step=stepIgnoreMissing --invariant=fraudOnlyWhenComplete
//     → 違反。期限にそろわずに締めた日の入場を、不正と決める。
//   quint run "不正の決定と片付けの重なり_直す前.qnt" --step=stepUnproven --invariant=fraudOnlyWhenProvable
//     → 違反。判定が不正かだけを確かめずに決めると、不正と示せない入場を不正とする。
//   quint run "不正の決定と片付けの重なり_直す前.qnt" --step=stepAskedAsRead --invariant=neverFraudAfterAsked
//     → 違反。まだ尋ねていないと読んだまま確定すると、不正とは決めなかったと聞いた持ち主に、後から不正だと伝える（BDD-ADMISSION-SETTLEMENT-025）。
//   quint run "不正の決定と片付けの重なり_直す前.qnt" --step=stepPaidUnasked --invariant=paidOnlyWhenAsked
//     → 違反。尋ねたかを確かめずに買い足しとすると、不正かを調べている途中の入場の代金を受け取る。
module fraud_and_waiver_before {
  // 決める処理。榊の決定は、二度送られることがある。
  pure val DECISIONS: str -> str = Map("榊の決定" -> "fraud", "榊の決定の二度目" -> "fraud", "期限の片付け" -> "waived", "買い足し" -> "paid", "買い足すかを尋ねる" -> "asked")

  var complete: bool           // 記録がそろって締めた。途中で変わらない
  var provable: bool           // 判定が不正である。後から集まった事実で、不正と示せるようになることがある
  var asked: bool              // 買い足すかを尋ねた。不正とは決めなかったと、持ち主に伝えたことになる
  var askedThenFraud: bool     // 尋ねた後に、不正と決めた（検査のためだけに持つ）
  var paidUnasked: bool        // 尋ねていないのに、買い足しとした（検査のためだけに持つ）
  var reason: str              // "none"（調べている）、"fraud"（不正）、"paid"（一回分を買い足した）、"waived"（主催者の負担）
  var reading: Set[str]        // 「調べている」と読み終えて、まだ確定していない処理
  var appealing: bool          // 「不正」と読み終えて、まだ確定していない異議
  var told: List[str]          // 持ち主に伝えた扱い（検査のためだけに持つ）
  var appealed: bool           // 異議が通った（検査のためだけに持つ）

  action init = {
    nondet c = Set(true, false).oneOf()
    nondet v = Set(true, false).oneOf()
    initWith(c, v)
  }
  action initWith(c: bool, v: bool): bool = all {
    complete' = c, provable' = v, asked' = false, askedThenFraud' = false, paidUnasked' = false, reason' = "none", reading' = Set(), appealing' = false, told' = [], appealed' = false,
  }
  action keepAsked = all { asked' = asked, askedThenFraud' = askedThenFraud, paidUnasked' = paidUnasked }
  action keepWorld = all { complete' = complete, provable' = provable, keepAsked }
  // 判定に使える事実が後から集まり、不正と示せるようになる。
  action findProof = all {
    not(provable), provable' = true, complete' = complete, keepAsked,
    reason' = reason, reading' = reading, appealing' = appealing, told' = told, appealed' = appealed,
  }

  action read(d: str): bool = all {
    reason == "none", not(reading.contains(d)), DECISIONS.get(d) == "paid" implies asked, Set("asked", "fraud").contains(DECISIONS.get(d)) implies not(asked), reading' = reading.union(Set(d)),
    keepWorld, reason' = reason, appealing' = appealing, told' = told, appealed' = appealed,
  }
  // freshReason が偽なら、「調べている」と読んだまま確定する。needsComplete が偽なら、記録がそろったかを見ない。
  action commit(d: str, freshReason: bool, needsComplete: bool, needsProof: bool, freshAsked: bool, askedFirst: bool): bool = {
    val wanted = DECISIONS.get(d)
    val allowed = and {
      freshReason implies reason == "none",
      wanted == "fraud" implies (needsProof implies provable) and (needsComplete implies complete) and (freshAsked implies not(asked)),
      wanted == "asked" implies not(asked),
      wanted == "paid" implies (askedFirst implies asked),
    }
    all {
      reading.contains(d), reading' = reading.exclude(Set(d)), complete' = complete, provable' = provable, appealing' = appealing, appealed' = appealed,
      asked' = (asked or (allowed and wanted == "asked")),
      askedThenFraud' = (askedThenFraud or (allowed and wanted == "fraud" and asked)),
      paidUnasked' = (paidUnasked or (allowed and wanted == "paid" and not(asked))),
      reason' = if (allowed and wanted != "asked") wanted else reason, told' = if (allowed and wanted != "asked") told.append(wanted) else told,
    }
  }

  // 異議が通れば、理由だけが、主催者の負担に変わる。確定の時点でも、理由が不正でなければ拒む。
  action readAppeal = all {
    reason == "fraud", not(appealing), appealing' = true,
    keepWorld, reason' = reason, reading' = reading, told' = told, appealed' = appealed,
  }
  action commitAppeal = all {
    appealing, appealing' = false, keepWorld, reading' = reading, told' = told,
    if (reason == "fraud") all { reason' = "waived", appealed' = true } else all { reason' = reason, appealed' = appealed },
  }
  action stutter = all { keepWorld, reason' = reason, reading' = reading, appealing' = appealing, told' = told, appealed' = appealed }

  action step = stepDecideAsRead
  // 案1：読んだまま確定する。
  action stepDecideAsRead = { nondet d = DECISIONS.keys().oneOf() any { read(d), commit(d, false, true, true, true, true), findProof, readAppeal, commitAppeal, stutter } }
  // 案2：確定の時点の理由は確かめるが、記録がそろって締めたかを見ない。
  action stepIgnoreMissing = { nondet d = DECISIONS.keys().oneOf() any { read(d), commit(d, true, false, true, true, true), findProof, readAppeal, commitAppeal, stutter } }

  // 案3：確定の時点の理由と、記録がそろって締めたかは確かめるが、判定が不正かを見ない。
  action stepUnproven = { nondet d = DECISIONS.keys().oneOf() any { read(d), commit(d, true, true, false, true, true), findProof, readAppeal, commitAppeal, stutter } }

  // 案4：不正と決める時に、買い足すかを尋ねたかを、確定の時点で確かめない。
  action stepAskedAsRead = { nondet d = DECISIONS.keys().oneOf() any { read(d), commit(d, true, true, true, false, true), findProof, readAppeal, commitAppeal, stutter } }
  // 案5：買い足しとする時に、尋ねたかを、読む時も確定する時も確かめない。
  action readUnasked(d: str): bool = all {
    reason == "none", not(reading.contains(d)), reading' = reading.union(Set(d)),
    keepWorld, reason' = reason, appealing' = appealing, told' = told, appealed' = appealed,
  }
  action stepPaidUnasked = { nondet d = DECISIONS.keys().oneOf() any { readUnasked(d), commit(d, true, true, true, true, false), findProof, readAppeal, commitAppeal, stutter } }

  val toldOnce = told.length() <= 1
  // 伝えた扱いのまま変わらない。変わるのは、異議で不正が主催者の負担になるときだけである。
  val reasonStays = told.length() > 0 implies reason == (if (appealed) "waived" else told[0])
  val fraudOnlyWhenComplete = told.select(r => r == "fraud").length() > 0 implies complete
  val neverFraudAfterAsked = not(askedThenFraud)
  val paidOnlyWhenAsked = not(paidUnasked)
  val fraudOnlyWhenProvable = told.select(r => r == "fraud").length() > 0 implies provable
}
