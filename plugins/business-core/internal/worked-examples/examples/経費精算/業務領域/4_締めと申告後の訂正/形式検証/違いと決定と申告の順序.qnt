// 申告した後に内訳が何度も変わり、決定、修正申告、更正の請求がどの順に続いても、片付いていない違いを片付いたと示さないか（直した後）。
// 確かめる決まりと、性質の名前：
//   業務知識 状態不変条件4「納めた税金が少なすぎる年は、片付いたと示さない」             underpaidStaysOpen
//   業務知識 状態不変条件3「決定は、決めた時と同じ違いにだけ効く」、導出「片付いているか」 settledOnlyWhenDecided
//   業務知識 導出「申告した内容」                                                          filedMatchesOffice
//
// 一つの行いは、槙野の一つの操作か、税務署の一つの知らせである。読んだ後の割り込みは「見た後に変わった内訳.qnt」で調べる。
// 捨てたもの：締める操作、日付、金額の大きさ、理由、残っている件。内訳は二行にした。増える行と減る行が一つずつあれば、向きが逆の違いも、打ち消し合いも起きる。
//
//   quint verify "違いと決定と申告の順序.qnt" --backend=tlc --invariants underpaidStaysOpen settledOnlyWhenDecided filedMatchesOffice → 違反なし
//   quint test "違いと決定と申告の順序.qnt" → 普通の流れと、結果が分かれる例
module differences_and_filings {
  type Content = { prop: int, rent: int }
  // 効いた申告の一件。確定申告と修正申告はすべての行に、請求は認められた行に、税務署の更正は決め直された行にだけ効く。
  type Effect = { content: Content, lines: Set[str] }
  type Decision = { choice: str, effect: str, filed: Content, now: Content }
  type Claim = { waiting: bool, content: Content, lines: Set[str] }
  pure val LINES: Set[str] = Set("小道具", "家賃")
  // 金額は、違いの向きと打ち消し合いが分かる最小の数にした。小道具は0から1へ増え、家賃は3から2か1へ減りうる。
  pure val CONTENTS: Set[Content] = tuples(Set(0, 1), Set(1, 2, 3)).map(((p, r)) => { prop: p, rent: r })
  pure val FIRST: Content = { prop: 0, rent: 3 }
  pure val NO_CLAIM: Claim = { waiting: false, content: FIRST, lines: Set() }
  pure val NO_DECISION: Decision = { choice: "none", effect: "none", filed: FIRST, now: FIRST }
  pure val MOST_FILINGS: int = 3                // 探索の上限。業務の上限ではない

  pure def total(c: Content): int = c.prop + c.rent
  pure def amount(c: Content, line: str): int = if (line == "小道具") c.prop else c.rent
  pure def differing(a: Content, b: Content): Set[str] = LINES.filter(l => amount(a, l) != amount(b, l))
  pure def replaced(base: Content, by: Content, lines: Set[str]): Content =
    { prop: if (lines.contains("小道具")) by.prop else base.prop, rent: if (lines.contains("家賃")) by.rent else base.rent }
  // 行ごとに、最後に効いた申告の金額をとる。
  pure def inForceOf(es: List[Effect]): Content = es.foldl(FIRST, (c, e) => replaced(c, e.content, e.lines))

  var now: Content             // いまの正しい内訳
  var effects: List[Effect]    // 記録に残る、効いた申告
  var filings: int             // 出した申告と請求と、税務署の更正の数（探索の上限のためだけに持つ）
  var claim: Claim             // 結果を待っている更正の請求
  var last: Decision           // 最後の決定
  var phase: str               // "期限まで"、"期限の後"、"請求の期限の後"
  var moves: bool              // 経費が変わると、税金か繰り越す赤字も変わる年か。途中で変わらない
  var office: Content          // 税務署の側で効いている内容（検査のためだけに持つ）
  var kept: { filed: Content, now: Content } // 最後の決定が「直さない」なら、その時に槙野が見ていた、申告した内容と正しい内訳（検査のためだけに持つ）

  val filed = inForceOf(effects)
  def effectOf(f: Content, n: Content): str =
    if (not(moves) or total(f) == total(n)) "変わらない" else if (total(n) < total(f)) "少なすぎた" else "多すぎた"

  action init = { nondet m = Set(true, false).oneOf() initWith(m) }
  action initWith(m: bool): bool = all {
    now' = FIRST, effects' = [], filings' = 0, claim' = NO_CLAIM, last' = NO_DECISION,
    phase' = "期限まで", moves' = m, office' = FIRST, kept' = { filed: FIRST, now: FIRST },
  }
  action keepFiling = all { effects' = effects, filings' = filings, claim' = claim, office' = office }
  action keepDecision = all { last' = last, kept' = kept }
  action keepWorld = all { phase' = phase, moves' = moves }

  // 明細が届く、割合の誤りが分かるなどして、正しい内訳が変わる。元に戻ることもある。
  action change(c: Content): bool = all { c != now, now' = c, keepFiling, keepDecision, keepWorld }
  action pass = all {
    phase' = if (phase == "期限まで") "期限の後" else "請求の期限の後", moves' = moves, now' = now, keepFiling, keepDecision,
  }
  // 期限までの申告と、期限の後の修正申告。前に締めた古い内容で出してしまうこともあるので、どの内容でも出せるとする。
  action submit(c: Content): bool = all {
    filings < MOST_FILINGS, filings' = filings + 1,
    effects' = effects.append({ content: c, lines: LINES }), office' = c,
    claim' = claim, now' = now, keepDecision, keepWorld,
  }

  // 更正の請求。出しただけでは、申告した内容は変わらない。
  action sendClaim(c: Content): bool = all {
    phase == "期限の後", effects.length() > 0, not(claim.waiting), filings < MOST_FILINGS, filings' = filings + 1,
    differing(filed, c).size() > 0, claim' = { waiting: true, content: c, lines: differing(filed, c) },
    effects' = effects, office' = office, now' = now, keepDecision, keepWorld,
  }
  // 税務署の知らせ。認めた行が、全部、一部、無しのどれのこともある。
  action answer(lines: Set[str]): bool = all {
    claim.waiting, lines.subseteq(claim.lines), claim' = NO_CLAIM, filings' = filings,
    office' = replaced(office, claim.content, lines),
    effects' = if (lines == Set()) effects else effects.append({ content: claim.content, lines: lines }),
    // 答えが届いたら、前の決定は効かない。残った違いは、あらためて決める。
    last' = NO_DECISION, kept' = { filed: FIRST, now: FIRST }, now' = now, keepWorld,
  }
  // 税務署の更正。請求が無くても、税務署が決め直した行だけが、税務署の決めた内容になる。前の決定は消さない。
  action reassess(c: Content, lines: Set[str]): bool = all {
    effects.length() > 0, filings < MOST_FILINGS, filings' = filings + 1,
    lines.exists(l => amount(c, l) != amount(filed, l)),
    effects' = effects.append({ content: c, lines: lines }), office' = replaced(office, c, lines),
    claim' = claim, now' = now, keepDecision, keepWorld,
  }
  action decide(choice: str): bool = {
    val e = effectOf(filed, now)
    all {
      effects.length() > 0, filed != now, not(claim.waiting),
      choice == "直す" implies e != "変わらない" and not(e == "多すぎた" and phase == "請求の期限の後"),
      last' = { choice: choice, effect: e, filed: filed, now: now },
      kept' = if (choice == "直さない") { filed: filed, now: now } else { filed: FIRST, now: FIRST },
      now' = now, keepFiling, keepWorld,
    }
  }
  action stutter = all { now' = now, keepFiling, keepDecision, keepWorld }

  action step = {
    nondet c = CONTENTS.oneOf()
    nondet choice = Set("直す", "直さない").oneOf()
    nondet lines = LINES.powerset().oneOf()
    any { change(c), pass, submit(c), sendClaim(c), answer(lines), decide(choice), reassess(c, lines), stutter }
  }

  // 業務知識の導出「片付いているか」。
  val settled = effects.length() > 0 and not(claim.waiting) and or {
    filed == now,
    last.filed == filed and last.now == now and last.choice == "直さない" and last.effect != "少なすぎた",
    phase == "請求の期限の後" and total(now) > total(filed),
  }

  // 納めた税金が少なすぎる間は、何を決めても、片付いたと示さない。
  val underpaidStaysOpen = (moves and total(now) < total(office)) implies not(settled)
  // 片付いたと示すのは、違いが一行も無いか、いまと同じ違いを見て「直さない」と決めたか、もう請求できないときだけである。
  val settledOnlyWhenDecided = settled implies or {
    office == now, kept == { filed: office, now: now }, phase == "請求の期限の後" and total(now) > total(office),
  }
  // 記録から求めた「申告した内容」が、税務署の側で効いている内容と同じである。
  val filedMatchesOffice = filed == office

  // 業務の前提の出来事5、10、11。小道具を足して「直さない」と決め、家賃の誤りが分かり、修正申告で片付く。
  run ordinaryTest =
    initWith(true).then(submit(FIRST)).then(pass).then(change({ prop: 1, rent: 3 })).then(decide("直さない")).expect(settled)
      .then(change({ prop: 1, rent: 1 })).expect(not(settled))
      .then(submit({ prop: 1, rent: 1 })).expect(settled and kept.now == { prop: 1, rent: 3 })
  // 請求が認められ、片付く。
  run claimAcceptedTest =
    initWith(true).then(submit(FIRST)).then(pass).then(change({ prop: 1, rent: 3 })).then(decide("直す"))
      .then(sendClaim({ prop: 1, rent: 3 })).expect(not(settled) and filed == FIRST)
      .then(answer(Set("小道具"))).expect(settled)
  // 請求が認められず、申告した内容は元のままである。あらためて「直さない」と決めると片付く。
  run claimRefusedTest =
    initWith(true).then(submit(FIRST)).then(pass).then(change({ prop: 1, rent: 3 }))
      .then(sendClaim({ prop: 1, rent: 3 })).then(answer(Set())).expect(not(settled) and filed == FIRST)
      .then(decide("直さない")).expect(settled)
  // 請求の結果を待つ間に、家賃の誤りで修正申告をし、その後に請求が認められる。家賃は修正申告のままである。
  run claimAfterAmendmentTest =
    initWith(true).then(submit(FIRST)).then(pass).then(change({ prop: 1, rent: 3 })).then(sendClaim({ prop: 1, rent: 3 }))
      .then(change({ prop: 1, rent: 1 })).then(submit({ prop: 1, rent: 1 })).expect(not(settled))
      .then(answer(Set("小道具"))).expect(filed == { prop: 1, rent: 1 } and settled)
  // 増えた行と減った行が打ち消し合い、合計は同じでも、決めるまで片付かない。
  run offsetTest =
    initWith(true).then(submit(FIRST)).then(change({ prop: 1, rent: 2 })).expect(total(now) == total(filed) and not(settled))
      .then(decide("直さない")).expect(settled)
  // 少なすぎたまま「直さない」と決めても、片付かない。
  run underpaidKeptTest =
    initWith(true).then(submit(FIRST)).then(pass).then(change({ prop: 0, rent: 1 })).then(decide("直さない")).expect(not(settled) and kept.now == now)
  // 片付いた年を、税務署が小道具だけ決め直す。家賃は変わらず、違いが片付いていないものとして現れる。BDD-YEAR-CLOSING-032。
  run reassessedTest =
    initWith(true).then(submit({ prop: 1, rent: 2 })).then(change({ prop: 1, rent: 2 })).then(pass).expect(settled)
      .then(reassess({ prop: 0, rent: 3 }, Set("小道具"))).expect(filed == { prop: 0, rent: 2 } and not(settled))
      .then(decide("直さない")).expect(settled)
  // 期限を過ぎた請求は出せない。
  run claimTooLateTest =
    initWith(true).then(submit(FIRST)).then(change({ prop: 1, rent: 3 })).then(pass).then(pass).expect(settled)
      .then(sendClaim({ prop: 1, rent: 3 })).fail()
}
