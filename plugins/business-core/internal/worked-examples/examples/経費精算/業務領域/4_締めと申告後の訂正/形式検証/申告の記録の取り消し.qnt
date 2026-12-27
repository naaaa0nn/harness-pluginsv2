// 書き間違えた申告の記録を直した後に、申告した内容と、片付いているかを取り違えないか。
// 確かめる決まりと、性質の名前：
//   業務知識 行為「申告の記録を直す」、「出来事の順序」                                   filedMatchesOffice
//   業務知識 状態不変条件3「決定は、決めた時と同じ違いにだけ効く」、「片付いているか」     settledOnlyWhenDecided
//   業務知識 状態不変条件4「納めた税金が少なすぎる年は、片付いたと示さない」               underpaidStaysOpen
//
// 書き間違いに気づくまでは、記録が税務署の側と違うのは当然なので、三つの性質は、書き間違いがすべて直っている時だけ調べる。
// 捨てたもの：答えを待っている請求、請求の期限（「違いと決定と申告の順序.qnt」で調べる）、日付、税務署の更正。
// 税務署の更正は、認められた行だけを変える点で、請求への答えと同じである。
// 記録は三件まで、書き間違いは一件まで、小道具と家賃の金額は二通りずつとした。内訳の変更と決定の回数に上限は無い。
//
//   quint verify "申告の記録の取り消し.qnt" --backend=tlc --invariants filedMatchesOffice settledOnlyWhenDecided underpaidStaysOpen → 違反なし
//   quint test "申告の記録の取り消し.qnt" → 書き間違いを直す例
module corrected_filings {
  type Content = { prop: int, rent: int }
  // 記録の一件。kind は "申告"（すべての行が変わる）か "答え"（lines の行だけが変わる）。
  // wrote は記録した内容、truth は税務署の側で起きた内容。real が偽なら、出していない申告か、出していない請求への答えを記録した。
  type Entry = { kind: str, wrote: Content, lines: Set[str], truth: Content, trueLines: Set[str], real: bool, dropped: bool }
  type Decision = { made: bool, choice: str, filed: Content, now: Content, at: int }   // at は、決めた時にあった記録の数
  type Rules = {
    keepsPlace: bool,      // 直した記録は、元の記録の順を引き継ぐ
    comparesFiled: bool,   // 決定は、申告した内容が決めた時と同じ時だけ効く
    dropsAnswer: bool,     // 取り消した請求の答えは使わない
  }
  pure val ALL: Rules = { keepsPlace: true, comparesFiled: true, dropsAnswer: true }
  pure val LINES: Set[str] = Set("小道具", "家賃")
  pure val CONTENTS: Set[Content] = tuples(Set(0, 1), Set(1, 2)).map(((p, r)) => { prop: p, rent: r })
  pure val FIRST: Content = { prop: 0, rent: 2 }
  pure val MOST: int = 3

  pure def total(c: Content): int = c.prop + c.rent
  pure def replaced(base: Content, by: Content, lines: Set[str]): Content =
    { prop: if (lines.contains("小道具")) by.prop else base.prop, rent: if (lines.contains("家賃")) by.rent else base.rent }

  var now: Content             // いまの正しい内訳
  var entries: List[Entry]     // 申告の記録と、請求への答え
  var last: Decision           // 最後の決定
  var mistakes: int            // 書き間違えた回数（探索の上限のためだけに持つ）
  var office: Content          // 税務署の側で効いている内容（検査のためだけに持つ）
  var submitted: bool          // 本当に申告を出したことがある（検査のためだけに持つ）

  // 取り消していない記録から求めた、申告した内容。
  def filedOf(r: Rules, es: List[Entry]): Content =
    es.foldl(FIRST, (c, e) => if (e.dropped and (r.dropsAnswer or e.kind == "申告")) c else replaced(c, e.wrote, e.lines))
  def usable(es: List[Entry]): List[Entry] = es.select(e => not(e.dropped))
  def wrong(e: Entry): bool = not(e.dropped) and (not(e.real) or e.wrote != e.truth or e.lines != e.trueLines)
  val clean = entries.indices().forall(i => not(wrong(entries[i])))

  action init = all {
    now' = FIRST, entries' = [], mistakes' = 0, office' = FIRST, submitted' = false,
    last' = { made: false, choice: "", filed: FIRST, now: FIRST, at: 0 },
  }
  action change(c: Content): bool = all {
    c != now, now' = c, entries' = entries, last' = last, mistakes' = mistakes, office' = office, submitted' = submitted,
  }
  // 申告を出すか、請求への答えが届き、槙野が記録する。truth と wrote が違えば、書き間違いである。
  action add(kind: str, wrote: Content, truth: Content, lines: Set[str], trueLines: Set[str], real: bool): bool = {
    val e = { kind: kind, wrote: wrote, lines: if (kind == "申告") LINES else lines, truth: truth,
              trueLines: if (kind == "申告") LINES else trueLines, real: real, dropped: false }
    all {
      entries.length() < MOST,
      kind == "答え" implies usable(entries).length() > 0,
      not(real) implies wrote == truth and lines == trueLines,
      wrong(e) implies mistakes < 1,
      entries' = entries.append(e), mistakes' = if (wrong(e)) mistakes + 1 else mistakes,
      office' = if (real) replaced(office, e.truth, e.trueLines) else office, submitted' = (submitted or real),
      now' = now, last' = last,
    }
  }
  // 書き間違えた記録を取り消す。出した申告なら、正しい記録を足す。
  // 残る記録のいちばん初めは、確定申告でなければならない（「記録できる申告の種類」）。
  action correct(r: Rules, i: int): bool = {
    val e = entries[i]
    val fixed = { ...e, wrote: e.truth, lines: e.trueLines }
    val es =
      if (not(e.real)) entries.replaceAt(i, { ...e, dropped: true })
      else if (r.keepsPlace) entries.replaceAt(i, fixed)
      else entries.replaceAt(i, { ...e, dropped: true }).append(fixed)
    all {
      wrong(e),
      if (usable(es).length() == 0) true else usable(es)[0].kind == "申告",
      entries' = es, now' = now, last' = last, mistakes' = mistakes, office' = office, submitted' = submitted,
    }
  }
  // 槙野は、その時に示された、申告した内容といまの内訳の違いを見て決める。
  action decide(r: Rules, choice: str): bool = all {
    usable(entries).length() > 0, filedOf(r, entries) != now,
    last' = { made: true, choice: choice, filed: filedOf(r, entries), now: now, at: entries.length() },
    now' = now, entries' = entries, mistakes' = mistakes, office' = office, submitted' = submitted,
  }
  action stutter = all { now' = now, entries' = entries, last' = last, mistakes' = mistakes, office' = office, submitted' = submitted }

  // 「直す」と決めただけでは片付かず、何も決めていない時と同じなので、「直さない」だけを写す。
  // 申告では使った締めた内容を、答えでは認められた行を、書き間違えうる。
  action stepBy(r: Rules): bool = any {
    { nondet c = CONTENTS.oneOf() change(c) },
    { nondet c = CONTENTS.oneOf() nondet t = CONTENTS.oneOf() nondet real = Set(true, false).oneOf()
      add("申告", c, t, LINES, LINES, real) },
    { nondet c = CONTENTS.oneOf() nondet lines = LINES.powerset().oneOf() nondet trueLines = LINES.powerset().oneOf()
      nondet real = Set(true, false).oneOf()
      all { replaced(c, FIRST, lines.union(trueLines)) == FIRST, add("答え", c, c, lines, trueLines, real) } },
    { nondet i = entries.indices().oneOf() correct(r, i) },
    decide(r, "直さない"), stutter,
  }

  // 決めた後に届いた答えがあれば、決定は効かない。取り消した答えは、届かなかったものとして数える。
  def answeredAfter(at: int): bool =
    entries.indices().exists(i => i >= at and entries[i].kind == "答え" and not(entries[i].dropped))
  def settled(r: Rules): bool = {
    val filed = filedOf(r, entries)
    usable(entries).length() > 0 and or {
      filed == now,
      last.made and last.choice == "直さない" and not(answeredAfter(last.at)) and last.now == now
        and (r.comparesFiled implies last.filed == filed) and not(total(last.now) < total(last.filed)),
    }
  }
  def matches(r: Rules): bool = clean implies filedOf(r, entries) == office
  // 片付いたと示すのは、違いが無いか、いまと同じ違いを見て「直さない」と決めた時だけである。
  def onlyDecided(r: Rules): bool = (clean and settled(r)) implies or {
    office == now, last.choice == "直さない" and last.filed == office and last.now == now,
  }
  def openIfUnder(r: Rules): bool = (clean and submitted and total(now) < total(office)) implies not(settled(r))

  action step = stepBy(ALL)
  val filedMatchesOffice = matches(ALL)
  val settledOnlyWhenDecided = onlyDecided(ALL)
  val underpaidStaysOpen = openIfUnder(ALL)

  // 使った締めた内容を間違えて記録し、違いを見て「直さない」と決める。記録を直すと違いが変わり、また片付かなくなる。
  run wrongContentTest = init.then(change({ prop: 1, rent: 2 }))
    .then(add("申告", FIRST, { prop: 1, rent: 1 }, LINES, LINES, true)).then(decide(ALL, "直さない")).expect(settled(ALL))
    .then(correct(ALL, 0)).expect(filedOf(ALL, entries) == { prop: 1, rent: 1 } and not(settled(ALL)))
  // 確定申告の書き間違いを、修正申告を記録した後で直しても、修正申告の内容のままである。
  run olderFixedTest = init.then(add("申告", { prop: 1, rent: 2 }, FIRST, LINES, LINES, true))
    .then(add("申告", { prop: 0, rent: 1 }, { prop: 0, rent: 1 }, LINES, LINES, true))
    .then(correct(ALL, 0)).expect(filedOf(ALL, entries) == { prop: 0, rent: 1 })
  // 出していない修正申告の記録を取り消すと、前の申告との違いに戻り、前の決定がまた効く。
  run neverFiledTest = init.then(add("申告", FIRST, FIRST, LINES, LINES, true)).then(change({ prop: 1, rent: 2 })).then(decide(ALL, "直さない"))
    .then(add("申告", { prop: 1, rent: 1 }, { prop: 1, rent: 1 }, LINES, LINES, false)).expect(not(settled(ALL)))
    .then(correct(ALL, 1)).expect(filedOf(ALL, entries) == FIRST and settled(ALL))
  // 認められた行を書き間違えた答えを直す。
  run wrongLinesTest = init.then(add("申告", FIRST, FIRST, LINES, LINES, true)).then(change({ prop: 1, rent: 1 }))
    .then(add("答え", { prop: 1, rent: 1 }, { prop: 1, rent: 1 }, LINES, Set("小道具"), true)).expect(settled(ALL))
    .then(correct(ALL, 1)).expect(filedOf(ALL, entries) == { prop: 1, rent: 2 } and not(settled(ALL)))
}
