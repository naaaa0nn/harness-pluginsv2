// 申告の記録、取消し、遅れた承認、年の替わりがどの順に重なっても、年の経費と申告との差が正しいかを調べる。
// 検証する資料：年ごとの経費の業務知識、年ごとの経費の永続化。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 年は二つ（1と2）。時刻は年で表し、3になると二つとも終わっている。1年目に払った立替は、1年目、2年目、3年目のどれにも承認されうる。立替は三件で、1年目に二件、2年目に1円が一件ある。1年目の一件目は2円で、二件目は、1円の場合と2円の場合を調べる。増えた立替と減った立替が両方ある年に、差額が0円になる場合と、ならない場合を分けるためである。
module filing_and_cancel {
  type Claim = { st: str, okYear: int }              // okYear は、承認した年。承認したことが無ければ 0
  type Filing = { items: Set[int], total: int }
  // 申告との差。出さない年は、given が偽である。
  type Gap = { given: bool, amount: int, added: Set[int], removed: Set[int] }
  type Entry = { year: int, sawNone: bool }          // year が 0 なら、記録を送っていない
  pure val CLAIMS: Set[int] = Set(1, 2, 3)
  pure val YEARS: Set[int] = Set(1, 2)
  pure val PAID: int -> int = Map(1 -> 1, 2 -> 1, 3 -> 2)
  pure val NONE: Filing = { items: Set(), total: -1 }     // 記録が無い
  pure val NO_GAP: Gap = { given: false, amount: 0, added: Set(), removed: Set() }
  pure val IDLE: Entry = { year: 0, sawNone: false }

  var amounts: int -> int                 // 立替の支払額。初めに決まり、変わらない
  var now: int
  var claims: int -> Claim                // 立替の状態。「申請中」と「否認」は、どちらも年の経費に入らないので、「申請中か否認」にまとめる
  var filings: int -> Filing              // 年ごとの申告の記録
  var screens: int -> Entry
  // ここから下は、検査のためだけに持つ。
  var twice: bool                         // 一つの年に、二度記録したことがある
  var changed: bool                       // 事業主が送った合計と内訳とは違うものを残したか、残した記録を変えたことがある
  var stranger: bool                      // 事業主でない人が記録したことがある
  var needless: bool                      // 条件がそろっているのに断ったことがある
  var careless: bool                      // 条件が欠けているのに受けたことがある
  var deaf: bool                          // もう望んだ結果になっているのに、そう答えなかったことがある
  var hasty: bool                         // 望んだ結果になっていないのに、もうそうなっていると答えたことがある

  // ---- 導く値 ----
  def sum(s: Set[int]): int = s.fold(0, (a, c) => a + amounts.get(c))
  // その年の経費に入っている立替。off は、数え方の決まりを変える。
  // 年ごとの経費の業務知識「年の経費の計算」：支払年がその年で、「承認」になっている立替の支払額を、すべて足す。
  // 年ごとの経費の業務知識「立替を数える年」：立替をどの年の経費に数えるかは、支払日だけで決まる。
  def counted(off: str, y: int): Set[int] = CLAIMS.filter(c => and {
    claims.get(c).st == "承認",
    off != "closeYear" or claims.get(c).okYear == PAID.get(c),
    (if (off == "byApproval") claims.get(c).okYear else PAID.get(c)) == y,
  })
  def everCounted(y: int): Set[int] = CLAIMS.filter(c => claims.get(c).st != "申請中か否認" and PAID.get(c) == y)
  def filed(y: int): bool = filings.get(y) != NONE
  // off は、申告との差の求め方の決まりを変える。
  def gap(off: str, y: int): Gap = {
    val now_ = counted("", y)
    val then_ = if (filed(y)) filings.get(y) else { items: Set(), total: 0 }
    // 年ごとの経費の業務知識「申告との差の計算」：差額は、今の年の経費から、申告の合計を引いて出す。
    val both = now_.exclude(then_.items) != Set() and then_.items.exclude(now_) != Set()
    val amount = if (off == "reversed") then_.total - sum(now_) else if (off == "zeroWhenBoth" and both) 0 else sum(now_) - then_.total
    // 年ごとの経費の業務知識「申告との差の計算」：申告を記録していない年は、比べる相手が無いので、申告との差を出さない。
    if (not(filed(y)) and off != "withoutFiling") NO_GAP
    // 年ごとの経費の業務知識「申告との差」：差額が0円でも、増えた立替と減った立替があれば見せる。
    else if (off == "hideZero" and amount == 0) { given: true, amount: 0, added: Set(), removed: Set() }
    // 年ごとの経費の業務知識「申告との差」：増えた立替は、申告の内訳に無く、今の年の経費の内訳にある立替である。
    // 年ごとの経費の業務知識「申告との差」：減った立替は、申告の内訳にあり、今の年の経費の内訳に無い立替である。
    else { given: true, amount: amount, added: now_.exclude(then_.items), removed: then_.items.exclude(now_) }
  }

  // second は、二件目の支払額。
  action start(second: int): bool = all {
    amounts' = Map(1 -> 2, 2 -> second, 3 -> 1), now' = 1, claims' = CLAIMS.mapBy(_ => { st: "申請中か否認", okYear: 0 }), filings' = YEARS.mapBy(_ => NONE), screens' = Set(1, 2).mapBy(_ => IDLE),
    twice' = false, changed' = false, stranger' = false, needless' = false, careless' = false, deaf' = false, hasty' = false,
  }
  action init = { nondet second = Set(1, 2).oneOf() start(second) }
  action keepChecks = all { amounts' = amounts, twice' = twice, changed' = changed, stranger' = stranger, needless' = needless, careless' = careless, deaf' = deaf, hasty' = hasty }

  // 承認することと取り消すことは、立替の申請と承認の操作である。支払日より前には、立替が無い。
  // 立替の申請と承認の業務知識「申請の条件」：支払日が、まだ来ていない日ではない
  action approve(c: int): bool = all {
    claims.get(c).st == "申請中か否認", PAID.get(c) <= now, claims' = claims.set(c, { st: "承認", okYear: now }),
    now' = now, filings' = filings, screens' = screens, keepChecks,
  }
  // 立替の申請と承認の業務知識「取消しの条件」：事業主は、「承認」の立替を、理由を付けて取り消す。
  action cancel(c: int): bool = all {
    claims.get(c).st == "承認", claims' = claims.set(c, { ...claims.get(c), st: "取消し" }),
    now' = now, filings' = filings, screens' = screens, keepChecks,
  }
  // 年ごとの経費の業務知識「発生する時刻」：12月31日が終わり、1月1日の0時になった時に、年が替わる。
  action newYear = all { now < 3, now' = now + 1, claims' = claims, filings' = filings, screens' = screens, keepChecks }
  // 二つの画面から、記録を送り始めることがある。
  action begin(w: int, y: int): bool = all {
    screens.get(w).year == 0, screens' = screens.set(w, { year: y, sawNone: not(filed(y)) }),
    now' = now, claims' = claims, filings' = filings, keepChecks,
  }
  // 申告を記録する条件。off に渡した名前の条件だけを、確かめない。
  def mayFile(off: str, e: Entry, boss: bool, f: Filing): bool = and {
    // 年ごとの経費の業務知識「申告の記録の条件」：申告を記録できるのは、事業主だけである。
    off == "byOther" or boss,
    // 年ごとの経費の業務知識「申告の記録の条件」：その年が終わっている
    off == "openYear" or e.year < now,
    // 年ごとの経費の業務知識「申告の記録の条件」：内訳の立替が、どれも、その年の経費に入っているか、入っていたことがある
    if (off == "anyClaim") true
    else if (off == "onlyCurrent") f.items.subseteq(counted("", e.year))
    else f.items.subseteq(everCounted(e.year)),
    // 年ごとの経費の業務知識「申告の記録の条件」：合計が、内訳の立替の支払額を足した額と同じである。内訳が無ければ、合計は0円である
    off == "anyTotal" or f.total == sum(f.items),
    // 年ごとの経費の業務知識「申告の記録の条件」：その年の申告を、まだ記録していない
    if (off == "asRead") e.sawNone else not(filed(e.year)),
    // 次の一行は、条件を足したときに何が起きるかを見るためのもので、今の決まりでは、いつも成り立つ。
    off != "refuseEmpty" or f.items != Set(),
  }
  // もう記録してある、と答える条件。
  // 年ごとの経費の永続化「操作の競合」：同じとみなすのは、年、合計、内訳のすべてが同じ記録である。
  def recorded(off: str, e: Entry, boss: bool, f: Filing): bool = and {
    off != "refuseAgain", off != "asRead" or not(e.sawNone),
    boss, filed(e.year), off == "sameForAnyItems" or filings.get(e.year) == f,
  }
  // 年ごとの経費の永続化「操作の競合」：同じ年の申告を同時に記録したら、一つずつ順に確定する。後のほうは、先のほうの結果を見て、もう一度確かめる。
  action file(off: str, w: int, boss: bool, f: Filing): bool = {
    val e = screens.get(w)
    val already = recorded(off, e, boss, f)
    val ok = mayFile(off, e, boss, f) and not(already)
    // 受けるべき場面か。mayFile を使わず、一件ずつの言葉で書き直す。
    val must = boss and now > e.year and filings.get(e.year).total == -1 and sum(f.items) == f.total and
      f.items.forall(c => PAID.get(c) == e.year and (claims.get(c).st == "承認" or claims.get(c).st == "取消し"))
    val wanted = boss and filings.get(e.year).items == f.items and filings.get(e.year).total == f.total
    val kept = if (off == "recordNow") { items: counted("", e.year), total: sum(counted("", e.year)) } else f
    all {
      e.year != 0, screens' = screens.set(w, IDLE), filings' = if (ok) filings.set(e.year, kept) else filings,
      twice' = (twice or (ok and filed(e.year))),
      changed' = (changed or (ok and (kept != f or filed(e.year)))),
      stranger' = (stranger or (ok and not(boss))),
      needless' = (needless or (must and not(ok))),
      careless' = (careless or (ok and not(must))),
      deaf' = (deaf or (wanted and not(already))),
      hasty' = (hasty or (already and not(wanted))),
      now' = now, claims' = claims, amounts' = amounts,
    }
  }
  action stutter = all { now' = now, claims' = claims, filings' = filings, screens' = screens, keepChecks }

  action plan(off: str): bool = {
    nondet c = CLAIMS.oneOf()
    nondet w = Set(1, 2).oneOf()
    nondet y = YEARS.oneOf()
    nondet boss = Set(true, false).oneOf()
    nondet items = CLAIMS.powerset().oneOf()
    nondet wrong = Set(0, 1).oneOf()          // 合計が、内訳の額を足した額といくら違うか
    any {
      approve(c), cancel(c), newYear, begin(w, y),
      file(off, w, boss, { items: items, total: sum(items) + wrong }), stutter,
    }
  }
  // 今の決まり：どの条件も外さない。
  action step = plan("")

  // 年ごとの経費の業務知識「常に成り立つ条件」：事業主が承認していて取り消していない立替は、支払年の経費にだけ、一度数える。
  def countedOnce(off: str): bool = CLAIMS.forall(c => claims.get(c).st == "承認" implies YEARS.union(Set(3)).filter(y => c.in(counted(off, y))) == Set(PAID.get(c)))
  val countedInPaidYear = countedOnce("")
  // 年ごとの経費の業務知識「常に成り立つ条件」：申告の記録は、一つの年に一つだけで、残した後は変わらない。
  // 年ごとの経費の業務知識「申告の記録の条件」：その年の申告を、まだ記録していない
  val oneFiling = not(twice)
  // 年ごとの経費の業務知識「申告の記録の条件」：その年が終わっている
  val yearIsOver = YEARS.forall(y => filed(y) implies y < now)
  // 年ごとの経費の業務知識「申告の記録の条件」：内訳の立替が、どれも、その年の経費に入っているか、入っていたことがある
  val itemsBelong = YEARS.forall(y => filings.get(y).items.subseteq(everCounted(y)))
  // 年ごとの経費の業務知識「申告の記録の条件」：合計が、内訳の立替の支払額を足した額と同じである。内訳が無ければ、合計は0円である
  val totalIsSum = YEARS.forall(y => filed(y) implies filings.get(y).total == sum(filings.get(y).items))
  // 年ごとの経費の業務知識「常に成り立つ条件」：申告の記録は、一つの年に一つだけで、残した後は変わらない。
  // 年ごとの経費の業務知識「申告の記録」：申告してから記録するまでの間に年の経費が変わっても、事業主は、変わった後の年の経費ではなく、申告に使った合計と内訳を記録する。
  val filedAsSent = not(changed)
  // 差額が、増えた立替の支払額から減った立替の支払額を引いた額と、同じであることを調べる。
  // 年ごとの経費の業務知識「申告との差の計算」：差額は、今の年の経費から、申告の合計を引いて出す。
  def explained(off: str): bool = YEARS.forall(y => filed(y) implies gap(off, y).amount == sum(gap(off, y).added) - sum(gap(off, y).removed))
  val gapExplained = explained("")
  // 立替一件ごとに、申告の内訳と、立替の今の状態から、どちらに出るべきかを決めて比べる。
  // 年ごとの経費の業務知識「常に成り立つ条件」：申告の記録がある年は、申告の内訳と今の年の経費の内訳の違いを、すべて申告との差に含める。
  // 年ごとの経費の業務知識「申告との差」：差額が0円でも、増えた立替と減った立替があれば見せる。
  def changeShown(off: str): bool = YEARS.forall(y => filings.get(y).total != -1 implies CLAIMS.forall(c => {
    val before = filings.get(y).items.contains(c)
    val after = PAID.get(c) == y and claims.get(c).st == "承認"
    and { c.in(gap(off, y).added) iff (after and not(before)), c.in(gap(off, y).removed) iff (before and not(after)) }
  }))
  val everyChangeShown = changeShown("")
  // 年ごとの経費の業務知識「申告との差の計算」：申告を記録していない年は、比べる相手が無いので、申告との差を出さない。合計0円の申告を記録した年は、申告の記録があるので、申告との差を出す。
  def gapOnlyWhenFiled(off: str): bool = YEARS.forall(y => gap(off, y).given iff filings.get(y).total != -1)
  val gapNeedsFiling = gapOnlyWhenFiled("")
  // 減った立替にはいつも取消し理由があり、増えた立替にはいつも承認日があることを調べる。
  // 年ごとの経費の業務知識「申告後に差が出る場合」：申告の内訳と今の年の経費の内訳が違うのは、次の二つのどちらかが起きたときだけである。
  val reasonExists = YEARS.forall(y => and {
    gap("", y).removed.forall(c => claims.get(c).st == "取消し"),
    gap("", y).added.forall(c => claims.get(c).okYear > 0),
  })
  // 年ごとの経費の業務知識「申告の記録の条件」：申告を記録できるのは、事業主だけである。
  val onlyByBoss = not(stranger)
  // 次の二つの文を、二つの性質に分けて調べる。条件がそろえば断らないことと、条件が欠ければ受けないことである。
  // 年ごとの経費の業務知識「申告の記録の条件」：すべて満たせば申告の記録を残す。一つでも満たさなければ断り、すでにある申告の記録を変えない。
  // 年ごとの経費の業務知識「申告の記録」：申告に使った立替が一件も無い年も、事業主は、内訳なし、合計0円の申告を記録できる。
  val refusedOnlyWhenUnmet = not(needless)
  val acceptedOnlyWhenMet = not(careless)
  // 立替の申請と承認の永続化「再送への応答」：依頼した人が望んだ結果がもう成り立っていれば、プロダクトは「もうそうなっている」と答える。
  val sameRequestAnswered = not(deaf)
  // 年ごとの経費の永続化「操作の競合」：同じとみなすのは、年、合計、内訳のすべてが同じ記録である。
  val alreadyOnlyWhenTrue = not(hasty)

  action fileOk(w: int, items: Set[int]): bool = file("", w, true, { items: items, total: sum(items) })
  // 申告を記録した後に取り消す。申告との差はマイナス2になる。
  run cancelAfterRecordTest = start(2).then(approve(1)).then(newYear).then(begin(1, 1)).then(fileOk(1, Set(1))).then(cancel(1))
    .expect(gap("", 1).amount == -2 and gap("", 1).removed == Set(1) and gap("", 1).added == Set())
  // 申告を記録した後に、遅れて承認する。支払年の経費が増える。
  run lateApprovalTest = start(2).then(approve(1)).then(newYear).then(begin(1, 1)).then(fileOk(1, Set(1))).then(approve(2))
    .expect(gap("", 1).amount == 2 and gap("", 1).added == Set(2) and counted("", 2) == Set())
  // 内訳なし、合計0円で記録した後に、遅れて承認する。
  run emptyFilingTest = start(2).then(newYear).then(begin(1, 1)).then(fileOk(1, Set())).then(approve(1)).expect(filed(1) and gap("", 1).amount == 2)
  // 申告した後、記録する前に取り消す。申告の内訳のまま残る。
  run cancelBeforeRecordTest = start(2).then(approve(1)).then(newYear).then(begin(1, 1)).then(cancel(1)).then(fileOk(1, Set(1)))
    .expect(filings.get(1).total == 2 and gap("", 1).amount == -2)
  // 取り消した立替の支払額と、遅れて承認した立替の支払額が同じである。差額が0円でも、二件を申告との差に含める。
  run sameTotalTest = start(2).then(approve(1)).then(newYear).then(begin(1, 1)).then(fileOk(1, Set(1))).then(cancel(1)).then(approve(2))
    .expect(gap("", 1).amount == 0 and gap("", 1).removed == Set(1) and gap("", 1).added == Set(2))
  // 二つの画面が、どちらも記録は無いと読み、同じ申告を送る。一つだけ残り、後には、もう記録してあると答える。
  run sameFilingTest = start(2).then(approve(1)).then(newYear).then(begin(1, 1)).then(begin(2, 1)).then(fileOk(1, Set(1))).then(cancel(1)).then(fileOk(2, Set(1)))
    .expect(filings.get(1).items == Set(1) and sameRequestAnswered)
  // 二つの画面が、どちらも記録は無いと読み、内訳の違う申告を送る。先の一つだけが残る。
  run bothRecordTest = start(2).then(approve(1)).then(newYear).then(begin(1, 1)).then(begin(2, 1)).then(fileOk(1, Set(1))).then(fileOk(2, Set()))
    .expect(filings.get(1).items == Set(1))
  // 申告を記録しないまま、支払年の翌々年に承認する。支払年の経費に入り、申告との差は出ない。
  run notFiledTest = start(2).then(newYear).then(newYear).then(approve(1))
    .expect(claims.get(1).okYear == 3 and counted("", 1) == Set(1) and counted("", 3) == Set() and not(gap("", 1).given))
  // 取り消した立替より、遅れて承認した立替の支払額が少ない。増減が両方あり、申告との差はマイナス1になる。
  run bothWaysTest = start(1).then(approve(1)).then(newYear).then(begin(1, 1)).then(fileOk(1, Set(1))).then(cancel(1)).then(approve(2))
    .expect(gap("", 1).amount == -1 and gap("", 1).removed == Set(1) and gap("", 1).added == Set(2))
  // 申告の内訳に無い立替を、遅れて承認した後に取り消す。増えた立替から外れ、減った立替にも出ない。
  run cancelAddedTest = start(2).then(approve(1)).then(newYear).then(begin(1, 1)).then(fileOk(1, Set(1))).then(approve(2)).then(cancel(2))
    .expect(gap("", 1) == { given: true, amount: 0, added: Set(), removed: Set() })
}
