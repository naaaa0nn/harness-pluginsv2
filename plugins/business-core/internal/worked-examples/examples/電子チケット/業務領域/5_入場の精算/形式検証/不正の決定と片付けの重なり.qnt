// 超えた入場の片付けと、不正の決定が重なっても、持ち主に伝えた扱いが後から変わらないか（直した後）。
// 確かめる決まりと、性質の名前：
//   入場の精算の永続化 BDD-ADMISSION-SETTLEMENT-010「超えた入場の理由が無いこと」が変われば「拒む」     toldOnce、reasonStays
//   入場の精算の業務知識 遷移制約「数えないと決めたからは、移らない。異議で変わるのは、理由だけである」 toldOnce、reasonStays
//   入場の精算の永続化「不正と決めた入場の日は、記録がそろっている」                                     fraudOnlyWhenComplete
//   入場の精算の業務知識「不正と決める」                                                                 fraudOnlyWhenProvable
//   BDD-ADMISSION-SETTLEMENT-025「買い足すかをまだ尋ねていないこと」が変われば、不正の確定を「拒む」     neverFraudAfterAsked
//   入場の精算の業務知識「買い足しに応じる」、BDD-ADMISSION-SETTLEMENT-024                               paidOnlyWhenAsked、toldOnce
//
// どの処理も、「調べている」と読む一歩と、確定する一歩に分けた。間に、ほかの処理が先に確定できる。
// どの処理も、扱いがまだ決まっていないことと、買い足すかを尋ねたかどうかを、確定の時点でも確かめる。
// 買い足すかを尋ねても、扱いは「調べている」のままである。
//
// 捨てたもの：回数、時刻、代金の額。超えた入場は一件で、その日はもう締めてある。理由を変えるのは一行だけなので、一件で足りる。
// 記録がそろって締めた場合と、期限にそろわずに締めた場合の両方を試す。
//
//   quint verify "不正の決定と片付けの重なり.qnt" --backend=tlc --invariants toldOnce reasonStays fraudOnlyWhenComplete fraudOnlyWhenProvable neverFraudAfterAsked paidOnlyWhenAsked → 違反なし
//   quint test "不正の決定と片付けの重なり.qnt" → 重なりが起きる例
module fraud_and_waiver {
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
  // 理由がまだ無ければ決め、持ち主に伝える。もう決まっていれば拒む。
  // 不正と決めるのは、記録がそろい、判定が不正のときだけである。
  action commit(d: str): bool = {
    val wanted = DECISIONS.get(d)
    val allowed = and {
      reason == "none",
      wanted == "fraud" implies complete and provable and not(asked),
      wanted == "asked" implies not(asked),
      wanted == "paid" implies asked,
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

  action step = {
    nondet d = DECISIONS.keys().oneOf()
    any { read(d), commit(d), findProof, readAppeal, commitAppeal, stutter }
  }

  val toldOnce = told.length() <= 1
  // 伝えた扱いのまま変わらない。変わるのは、異議で不正が主催者の負担になるときだけである。
  val reasonStays = told.length() > 0 implies reason == (if (appealed) "waived" else told[0])
  val fraudOnlyWhenComplete = told.select(r => r == "fraud").length() > 0 implies complete
  val neverFraudAfterAsked = not(askedThenFraud)
  val paidOnlyWhenAsked = not(paidUnasked)
  val fraudOnlyWhenProvable = told.select(r => r == "fraud").length() > 0 implies provable

  // 重なりが起きる例
  // BDD-ADMISSION-SETTLEMENT-010：不正の決定が「調べている」と読んだ後に、期限の片付けが先に確定する。
  run waivedFirstTest =
    initWith(true, true).then(read("榊の決定")).then(read("期限の片付け")).then(commit("期限の片付け")).then(commit("榊の決定"))
      .expect(reason == "waived" and told == ["waived"])
  // 逆に、不正の決定が先に確定すれば、片付けが拒まれる。
  run fraudFirstTest =
    initWith(true, true).then(read("榊の決定")).then(read("期限の片付け")).then(commit("榊の決定")).then(commit("期限の片付け"))
      .expect(reason == "fraud" and told == ["fraud"])
  // 榊の決定が二度送られても、請求は一度である。
  run decidedTwiceTest =
    initWith(true, true).then(read("榊の決定")).then(read("榊の決定の二度目")).then(commit("榊の決定")).then(commit("榊の決定の二度目"))
      .expect(told == ["fraud"])
  // BDD-ADMISSION-SETTLEMENT-025：不正の決定が、まだ尋ねていないと読んだ後に、買い足すかを尋ねることが先に確定する。
  run askedFirstTest =
    initWith(true, true).then(read("榊の決定")).then(read("買い足すかを尋ねる")).then(commit("買い足すかを尋ねる")).then(commit("榊の決定"))
      .expect(reason == "none" and asked and told == [])
  // BDD-ADMISSION-SETTLEMENT-024：買い足しの返事を読んだ後に、期限の片付けが先に確定する。代金は受け取らない。
  run waivedBeforePaidTest =
    initWith(true, false).then(read("買い足すかを尋ねる")).then(commit("買い足すかを尋ねる")).then(read("買い足し")).then(read("期限の片付け"))
      .then(commit("期限の片付け")).then(commit("買い足し")).expect(reason == "waived" and told == ["waived"])
  // 尋ねて、応じれば、買い足しになる。
  run paidTest =
    initWith(true, false).then(read("買い足すかを尋ねる")).then(commit("買い足すかを尋ねる")).then(read("買い足し")).then(commit("買い足し"))
      .expect(reason == "paid" and told == ["paid"])
  // 尋ねた後に、不正と示せる事実が見つかっても、不正の決定は始められない。
  run proofAfterAskedTest =
    initWith(true, false).then(read("買い足すかを尋ねる")).then(commit("買い足すかを尋ねる")).then(findProof).then(read("榊の決定")).fail()
  // 異議が通れば、理由だけが変わる。
  run appealTest =
    initWith(true, true).then(read("榊の決定")).then(commit("榊の決定")).then(readAppeal).then(commitAppeal)
      .expect(reason == "waived" and appealed)
  // そろわずに締めた日の入場は、不正と決められないが、主催者の負担として片付けられる。
  run incompleteDayTest =
    initWith(false, true).then(read("榊の決定")).then(commit("榊の決定")).expect(reason == "none")
      .then(read("期限の片付け")).then(commit("期限の片付け")).expect(reason == "waived")
}
