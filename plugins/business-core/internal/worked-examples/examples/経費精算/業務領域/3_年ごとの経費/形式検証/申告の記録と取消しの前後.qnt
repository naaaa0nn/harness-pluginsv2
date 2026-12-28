// 申告の記録、取消し、遅れた承認、年の替わりがどの順に重なっても、年の経費と申告との差が正しいかを調べる。
// 検証する資料：年ごとの経費の抽象モデル。注記の I、A、O は、その資料の記号である。
// 年は二つ（1と2）。時刻は年で表し、3になると二つとも終わっている。立替は三件で、1年目に2円が二件、2年目に1円が一件ある。
module filing_and_cancel {
  type Claim = { st: str, late: bool }               // late は、支払年が終わってから承認したか
  type Filing = { items: Set[int], total: int }
  type Entry = { year: int, sawNone: bool }          // year が 0 なら、記録を送っていない
  pure val CLAIMS: Set[int] = Set(1, 2, 3)
  pure val YEARS: Set[int] = Set(1, 2)
  pure val PAID: int -> int = Map(1 -> 1, 2 -> 1, 3 -> 2)
  pure val AMOUNT: int -> int = Map(1 -> 2, 2 -> 2, 3 -> 1)
  pure val NONE: Filing = { items: Set(), total: -1 }     // 記録が無い
  pure val IDLE: Entry = { year: 0, sawNone: false }

  var now: int
  var claims: int -> Claim                // pending（申請中か否認）、approved（承認）、cancelled（取消し）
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
  pure def sum(s: Set[int]): int = s.fold(0, (a, c) => a + AMOUNT.get(c))
  // その年の経費に入っている立替。off は、数え方の決まりを変える。
  def counted(off: str, y: int): Set[int] = CLAIMS.filter(c => and {
    claims.get(c).st == "approved",
    not(off == "closeYear" and claims.get(c).late),
    PAID.get(c) + (if (off == "byApproval" and claims.get(c).late) 1 else 0) == y,
  })
  def everCounted(y: int): Set[int] = CLAIMS.filter(c => claims.get(c).st != "pending" and PAID.get(c) == y)
  def filed(y: int): bool = filings.get(y) != NONE
  def gap(y: int): int = sum(counted("", y)) - filings.get(y).total
  def added(y: int): Set[int] = counted("", y).exclude(filings.get(y).items)
  def removed(y: int): Set[int] = filings.get(y).items.exclude(counted("", y))
  // 画面に見せる、増えた立替と減った立替
  def shown(off: str, y: int): Set[int] = if (off == "hideZero" and gap(y) == 0) Set() else added(y).union(removed(y))

  action init = all {
    now' = 1, claims' = CLAIMS.mapBy(_ => { st: "pending", late: false }), filings' = YEARS.mapBy(_ => NONE), screens' = Set(1, 2).mapBy(_ => IDLE),
    twice' = false, changed' = false, stranger' = false, needless' = false, careless' = false, deaf' = false, hasty' = false,
  }
  action keepChecks = all { twice' = twice, changed' = changed, stranger' = stranger, needless' = needless, careless' = careless, deaf' = deaf, hasty' = hasty }

  // 承認することと取り消すことは、申請と承認の業務が決める。払う前の立替は無い。
  action approve(c: int): bool = all {
    claims.get(c).st == "pending", PAID.get(c) <= now, claims' = claims.set(c, { st: "approved", late: now > PAID.get(c) }),
    now' = now, filings' = filings, screens' = screens, keepChecks,
  }
  action cancel(c: int): bool = all {
    claims.get(c).st == "approved", claims' = claims.set(c, { ...claims.get(c), st: "cancelled" }),
    now' = now, filings' = filings, screens' = screens, keepChecks,
  }
  action newYear = all { now < 3, now' = now + 1, claims' = claims, filings' = filings, screens' = screens, keepChecks }
  // 二つの画面から、記録を送り始めることがある。
  action begin(w: int, y: int): bool = all {
    screens.get(w).year == 0, screens' = screens.set(w, { year: y, sawNone: not(filed(y)) }),
    now' = now, claims' = claims, filings' = filings, keepChecks,
  }
  // O1 の事前条件。off に渡した名前の条件だけを、確かめない。
  def mayFile(off: str, e: Entry, boss: bool, f: Filing): bool = and {
    off == "byOther" or boss,
    off == "openYear" or e.year < now,
    if (off == "anyClaim") true
    else if (off == "onlyCurrent") f.items.subseteq(counted("", e.year))
    else f.items.subseteq(everCounted(e.year)),
    off == "anyTotal" or f.total == sum(f.items),
    if (off == "asRead") e.sawNone else not(filed(e.year)),
    off != "refuseEmpty" or f.items != Set(),
  }
  // もうそうなっている、と答える条件。同じ年の、同じ合計と内訳の申告が、もう記録されている。
  def recorded(off: str, e: Entry, boss: bool, f: Filing): bool = and {
    off != "refuseAgain", off != "asRead" or not(e.sawNone),
    boss, filed(e.year), off == "sameForAnyItems" or filings.get(e.year) == f,
  }
  action file(off: str, w: int, boss: bool, f: Filing): bool = {
    val e = screens.get(w)
    val already = e.year != 0 and recorded(off, e, boss, f)
    val ok = mayFile(off, e, boss, f) and not(already)
    // 受けるべき場面か。mayFile を使わず、一件ずつの言葉で書き直す。
    val must = boss and now > e.year and filings.get(e.year).total == -1 and sum(f.items) == f.total and
      f.items.forall(c => PAID.get(c) == e.year and (claims.get(c).st == "approved" or claims.get(c).st == "cancelled"))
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
      now' = now, claims' = claims,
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

  // I1 承認していて取り消していない立替は、支払年にだけ、一度数える。
  def countedOnce(off: str): bool = CLAIMS.forall(c => claims.get(c).st == "approved" implies YEARS.union(Set(3)).filter(y => c.in(counted(off, y))) == Set(PAID.get(c)))
  val countedInPaidYear = countedOnce("")
  // I2 一つの年の申告の記録は、一つまでである。
  val oneFiling = not(twice)
  // I3 記録がある年は、終わっている。
  val yearIsOver = YEARS.forall(y => filed(y) implies y < now)
  // I4 内訳の立替は、その年の経費に入っているか、入っていたことがある。
  val itemsBelong = YEARS.forall(y => filings.get(y).items.subseteq(everCounted(y)))
  // I5 申告の合計は、内訳の額を足した額である。
  val totalIsSum = YEARS.forall(y => filed(y) implies filings.get(y).total == sum(filings.get(y).items))
  // I6 記録は、事業主が申告に使ったと送った合計と内訳のままで、変わらない。
  val filedAsSent = not(changed)
  // I7 差額は、増えた立替の支払額から、減った立替の支払額を引いたものである。内訳が違えば、違う立替をすべて見せる。
  val gapExplained = YEARS.forall(y => filed(y) implies gap(y) == sum(added(y)) - sum(removed(y)))
  def changeShown(off: str): bool = YEARS.forall(y => filed(y) implies
    CLAIMS.forall(c => c.in(shown(off, y)) iff (c.in(filings.get(y).items) != c.in(counted("", y)))))
  val everyChangeShown = changeShown("")
  // I8 申告を記録したのは、事業主である。
  val onlyByBoss = not(stranger)
  // A1 条件がそろえば断らない。A2 条件が欠ければ受けない。
  val refusedOnlyWhenUnmet = not(needless)
  val acceptedOnlyWhenMet = not(careless)
  // A3 もう望んだ結果になっていれば、断らずにそう答える。なっていなければ、そう答えない。
  val sameRequestAnswered = not(deaf)
  val alreadyOnlyWhenTrue = not(hasty)

  action fileOk(w: int, items: Set[int]): bool = file("", w, true, { items: items, total: sum(items) })
  // 申告を記録した後に取り消す。申告との差はマイナス2になる。
  run cancelAfterRecordTest = init.then(approve(1)).then(newYear).then(begin(1, 1)).then(fileOk(1, Set(1))).then(cancel(1))
    .expect(gap(1) == -2 and removed(1) == Set(1) and added(1) == Set())
  // 申告を記録した後に、遅れて承認する。支払年の経費が増える。
  run lateApprovalTest = init.then(approve(1)).then(newYear).then(begin(1, 1)).then(fileOk(1, Set(1))).then(approve(2))
    .expect(gap(1) == 2 and added(1) == Set(2) and counted("", 2) == Set())
  // 内訳なし、合計0円で記録した後に、遅れて承認する。
  run emptyFilingTest = init.then(newYear).then(begin(1, 1)).then(fileOk(1, Set())).then(approve(1)).expect(filed(1) and gap(1) == 2)
  // 申告した後、記録する前に取り消す。申告の内訳のまま残る。
  run cancelBeforeRecordTest = init.then(approve(1)).then(newYear).then(begin(1, 1)).then(cancel(1)).then(fileOk(1, Set(1)))
    .expect(filings.get(1).total == 2 and gap(1) == -2)
  // 取り消した立替の支払額と、遅れて承認した立替の支払額が同じである。申告との差が0円でも、二件を見せる。
  run sameTotalTest = init.then(approve(1)).then(newYear).then(begin(1, 1)).then(fileOk(1, Set(1))).then(cancel(1)).then(approve(2))
    .expect(gap(1) == 0 and shown("", 1) == Set(1, 2))
  // 二つの画面が、どちらも記録は無いと読み、同じ申告を送る。一つだけ残り、後には、もう記録してあると答える。
  run sameFilingTest = init.then(approve(1)).then(newYear).then(begin(1, 1)).then(begin(2, 1)).then(fileOk(1, Set(1))).then(cancel(1)).then(fileOk(2, Set(1)))
    .expect(filings.get(1).items == Set(1) and sameRequestAnswered)
  // 二つの画面が、どちらも記録は無いと読み、内訳の違う申告を送る。先の一つだけが残る。
  run bothRecordTest = init.then(approve(1)).then(newYear).then(begin(1, 1)).then(begin(2, 1)).then(fileOk(1, Set(1))).then(fileOk(2, Set()))
    .expect(filings.get(1).items == Set(1))
}
