// 入口の端末か媒体が、どの一歩の間に壊れても、同じ1回で二人を入れず、入場の記録を失わないか。設計の手順をすべて守る場合。
// 確かめる失敗：ソフトウェアアーキテクチャの FAIL-3。破れうる業務の決まりと、性質の名前：
//   RULE-15「この入口で使った回数は、名簿の残りの回数以下である。別の人だったと決めた入場は数えない」  neverMoreThanListed
//   RULE-19「入場は、入口の名前と通し番号の組で見分け、同じ組は一件である」                          oneEntryPerNumber
//   RULE-20「入口が入れた入場を、一件も失わない」                                                    everyEntryKept
//       入口が入れた入場の記録は、いつ閉場しても、残った端末か媒体から本部へ取り込める。別の人だったという決定も、一件の中身として残る
//
// 業務の決まりに無く、設計にあるもの：媒体、端末の中の記録、表示、予備の端末、最後の一件の確認、媒体の交換、本部への取り込み、別の人だったという決定を新しい入場と同じ一件に書くこと。
// 一か所に書くごと、表示するごと、人を通すごとに一歩を分けた。どの一歩の間でも、端末も媒体も壊れる。
// 捨てたもの：退場、入場時の顔写真、時刻、係の人数。途中まで書けた一件は、端末が検出して無かったものとする（FAIL-3 の手順）。
// 先の入場が別の人だったかは、窓口係が決めるので、いつでもどちらにも決まりうるとした。入場は、番号3までである。
// 権利は二つで、名簿の残りは1回ずつである。同じ権利の券は、画面と紙で何度でも見せられる。本部への取り込みは、端末二台と今の媒体から、すべてを集めることとした。
// 端末と媒体を同時に失う場合（bothLost）は、入口を閉じる。その入口の記録が無くなることは、設計が受け入れた損失なので everyEntryKept から除く。
//
//   quint verify "端末と媒体の故障.qnt" --backend=tlc --invariants neverMoreThanListed oneEntryPerNumber everyEntryKept → 違反なし
//   quint test "端末と媒体の故障.qnt" → 引き継ぎと交換が最後まで終わる例と、拒む例
module terminal_failure {
  type Entry = { seq: int, right: str, over: int }  // over は、入ったのが別の人だったと窓口係が決めた、先の入場の番号。0 は、決めていない
  type Rules = {
    mediumFirst: bool,     // 媒体、端末の中の順に書く
    bothBeforeShow: bool,  // 両方に残ってから「入れてよい」と表示する
    mediumNeeded: bool,    // 媒体の挿さっていない端末は、表示しない
    readsMedium: bool,     // 予備の端末は、媒体の記録を読んでから再開する
    copiesInside: bool,    // 再開する端末は、媒体の記録を自分の中にも写す
    asksLast: bool,        // 最後の一件を通したか確かめ、通過済みか不明なら再び表示しない
    fullCopyOnly: bool,    // 新しい媒体は、写し終えて件数と最後の番号が一致してから使う
    oldRemoved: bool,      // 壊れて交換した媒体を、引き継ぎに使わない
    oldNotCollected: bool, // 壊れて交換した媒体から、本部に取り込まない
    countsOnce: bool,      // 同じ入場を別の人だったと二度決めても、一件として数える
    durable: bool,         // REQ-4。確定した記録は、電源が切れても残る
  }
  pure val DESIGN: Rules = {
    mediumFirst: true, bothBeforeShow: true, mediumNeeded: true, readsMedium: true, copiesInside: true,
    asksLast: true, fullCopyOnly: true, oldRemoved: true, oldNotCollected: true, countsOnce: true, durable: true,
  }
  pure val TERMINALS: Set[str] = Set("main", "spare")
  pure val RIGHTS: Set[str] = Set("A", "B")          // 名簿の残りは、どちらも1回
  pure val ENTRIES: Set[Entry] = tuples(1.to(MAX_SEQ), RIGHTS, 0.to(MAX_SEQ - 1)).filter(((n, r, o)) => o < n).map(((n, r, o)) => { seq: n, right: r, over: o })
  pure val MAX_SEQ: int = 3
  type Job = { stage: str, e: Entry }                // stage は none、first（片方に書いた）、firstShown（片方に書いただけで表示した）、both（両方に書いた）
  pure val NO_JOB: Job = { stage: "none", e: { seq: 0, right: "", over: 0 } }

  // 端末の状態：ready（入場を受け付ける）、copied（媒体と突き合わせた）、on（動いているが、媒体と突き合わせていない）、off（止まった）、dead（中の記録も読めない）
  var term: str -> str
  var mem: str -> Set[Entry]     // 端末の中の、確定した記録
  var job: str -> Job            // 書いている途中の一件。端末が止まると消える
  var medium: Set[Entry]         // 今の媒体の、確定した記録
  var mediumAt: str              // 今の媒体が挿さっている端末
  var mediumState: str           // full（使える）、broken（壊れた）、copying（新しい媒体へ写す途中）
  var old: Set[Entry]            // 壊れて交換した媒体に残る記録
  var shown: Set[Entry]          // 係が「入れてよい」の表示を見て、まだ通していない
  var passed: Entry -> int       // その許可で、実際に通した人数
  var bothLost: bool             // 端末と媒体を同時に失った
  var closed: bool               // 入口を閉じた

  action init = all {
    term' = Map("main" -> "ready", "spare" -> "on"), mem' = TERMINALS.mapBy(_ => Set()), job' = TERMINALS.mapBy(_ => NO_JOB),
    medium' = Set(), mediumAt' = "main", mediumState' = "full", old' = Set(), shown' = Set(), passed' = ENTRIES.mapBy(_ => 0),
    bothLost' = false, closed' = false,
  }
  action keepPeople = all { shown' = shown, passed' = passed }
  action keepMedium = all { medium' = medium, mediumAt' = mediumAt, mediumState' = mediumState, old' = old }
  action keepEnd = all { bothLost' = bothLost, closed' = closed }

  def lastOf(s: Set[Entry]): Set[Entry] = s.filter(e => s.forall(x => x.seq <= e.seq))
  def hasMedium(t: str): bool = mediumAt == t and mediumState == "full"
  // 判定に使う記録。媒体の記録を中に写さない案では、挿さっている媒体も読む。
  def view(rules: Rules, t: str): Set[Entry] = if (rules.copiesInside or not(rules.readsMedium) or not(hasMedium(t))) mem.get(t) else mem.get(t).union(medium)

  // 一件の入場。判定して一か所目に書く、二か所目に書く、表示する、人を通すことを、別の一歩にする。
  // 一台の端末の判定は直列なので、判定だけを終えて止まることは、始める前に止まることと同じである。
  action writeAt(t: str, toMedium: bool, e: Entry, stage: str): bool = all {
    medium' = if (toMedium) medium.union(Set(e)) else medium, mem' = if (toMedium) mem else mem.setBy(t, s => s.union(Set(e))),
    job' = job.set(t, if (stage == "none") NO_JOB else { stage: stage, e: e }),
    mediumAt' = mediumAt, mediumState' = mediumState, old' = old, term' = term, keepPeople, keepEnd,
  }
  // 残りから引く入場の件数。別の人だったと決めた入場は引かない。
  def used(rules: Rules, s: Set[Entry], r: str): int = {
    val mine = s.filter(e => e.right == r)
    val decided = mine.filter(e => e.over != 0)
    mine.size() - (if (rules.countsOnce) decided.map(e => e.over).size() else decided.size())
  }
  // over は、窓口係が、残りが無いと出た券について、別の人だったと決めた入場である。決定は、新しい入場と同じ一件に書く。
  action start(rules: Rules, t: str, r: str, over: int): bool = {
    val seen = view(rules, t)
    val e = { seq: seen.size() + 1, right: r, over: over }
    val alone = not(hasMedium(t))
    all {
      not(closed), job.get(t).stage == "none",
      if (alone) not(rules.mediumNeeded) and term.get(t) == "on" and mediumAt != t else term.get(t) == "ready",
      seen.size() < MAX_SEQ, over == 0 or (used(rules, seen, r) >= 1 and seen.exists(x => x.seq == over and x.right == r)),
      used(rules, seen.union(Set(e)), r) <= 1,
      writeAt(t, not(alone) and rules.mediumFirst, e, if (alone) "both" else "first"),
    }
  }
  action writeSecond(rules: Rules, t: str): bool = {
    val j = job.get(t)
    all { j.stage.in(Set("first", "firstShown")), writeAt(t, not(rules.mediumFirst), j.e, if (j.stage == "first") "both" else "none") }
  }
  action show(rules: Rules, t: str): bool = {
    val j = job.get(t)
    all {
      j.stage == "both" or (not(rules.bothBeforeShow) and j.stage == "first"),
      shown' = shown.union(Set(j.e)), passed' = passed,
      job' = job.set(t, if (j.stage == "both") NO_JOB else { stage: "firstShown", e: j.e }),
      term' = term, mem' = mem, keepMedium, keepEnd,
    }
  }
  // 表示を見た係が、人を通す。端末が止まった後でも起きる。
  action pass(e: Entry): bool = all {
    not(closed), shown.contains(e), shown' = shown.exclude(Set(e)), passed' = passed.setBy(e, n => n + 1),
    term' = term, mem' = mem, job' = job, keepMedium, keepEnd,
  }

  // 端末が、どの一歩の間でも止まる。gone なら、中の記録も読めない。係が見る前に表示が消えることもある。
  action crash(rules: Rules, t: str, gone: bool, seen: bool, torn: bool): bool = {
    val noOtherCopy = mediumAt == t and mediumState != "full"
    all {
      not(closed), term.get(t).in(Set("ready", "copied", "on")), torn implies not(rules.durable),
      term' = term.set(t, if (gone) "dead" else "off"), job' = job.set(t, NO_JOB),
      mem' = if (gone) mem.set(t, Set()) else mem,
      medium' = if (torn and mediumAt == t) medium.exclude(lastOf(medium)) else medium,
      mediumAt' = mediumAt, mediumState' = mediumState, old' = old,
      shown' = if (seen) shown else Set(), passed' = passed,
      bothLost' = (bothLost or noOtherCopy), closed' = (closed or (noOtherCopy and rules.fullCopyOnly)),
    }
  }
  action restart(t: str): bool = all {
    not(closed), term.get(t) == "off", term' = term.set(t, "on"), mem' = mem, job' = job, keepMedium, keepPeople, keepEnd,
  }
  // 止まった端末から媒体を抜き、もう一台に挿す。wrong は、壊れて交換した媒体を取り違えた場合である。
  action moveMedium(rules: Rules, t: str, wrong: bool): bool = all {
    not(closed), mediumAt != t, term.get(mediumAt).in(Set("off", "dead")), term.get(t) == "on",
    mediumState == "full" or (mediumState == "copying" and not(rules.fullCopyOnly)),
    wrong implies (not(rules.oldRemoved) and old != Set()),
    mediumAt' = t, medium' = if (wrong) old else medium, mediumState' = "full", old' = old,
    term' = term, mem' = mem, job' = job, keepPeople, keepEnd,
  }
  // 再開の前に、媒体と端末の中の記録を突き合わせる。
  action reconcile(rules: Rules, t: str): bool = {
    val all_ = mem.get(t).union(medium)
    all {
      not(closed), term.get(t) == "on", hasMedium(t), term' = term.set(t, "copied"),
      mem' = if (rules.readsMedium and rules.copiesInside) mem.set(t, all_) else mem,
      medium' = if (rules.readsMedium) all_ else medium,
      mediumAt' = mediumAt, mediumState' = mediumState, old' = old, job' = job, keepPeople, keepEnd,
    }
  }
  // 最後の一件を、実際に通したか確かめる。分かったと答えられるのは、事実と合うときだけである。いつでも「不明」と答えうる。
  action askLast(rules: Rules, t: str, answer: str): bool = {
    val last = lastOf(view(rules, t))
    all {
      not(closed), term.get(t) == "copied", hasMedium(t), term' = term.set(t, "ready"),
      rules.asksLast and answer == "通した" implies last.forall(e => passed.get(e) > 0),
      rules.asksLast and answer == "通していない" implies last.forall(e => passed.get(e) == 0),
      shown' = if (rules.asksLast and answer != "通していない") shown.exclude(last) else shown.union(last), passed' = passed,
      mem' = mem, job' = job, keepMedium, keepEnd,
    }
  }

  // 媒体が壊れる。端末の中に全件が無ければ、端末と媒体を同時に失ったことになる。
  action breakMedium = {
    val noOtherCopy = not(term.get(mediumAt).in(Set("ready", "copied")))
    all {
      not(closed), mediumState == "full", mediumState' = "broken", mediumAt' = mediumAt, medium' = medium, old' = old,
      term' = if (noOtherCopy) term else term.set(mediumAt, "copied"), job' = job.set(mediumAt, NO_JOB), mem' = mem,
      bothLost' = (bothLost or noOtherCopy), closed' = (closed or noOtherCopy), keepPeople,
    }
  }
  // 新しい媒体に替え、端末の中の記録を写し始める。古い媒体には、端末の中に無い一件が残りうる。
  action startCopy = all {
    not(closed), mediumState == "broken", term.get(mediumAt) == "copied", mediumState' = "copying", old' = medium, medium' = Set(), mediumAt' = mediumAt,
    term' = term, mem' = mem, job' = job, keepPeople, keepEnd,
  }
  action finishCopy = all {
    not(closed), mediumState == "copying", term.get(mediumAt) == "copied", mediumState' = "full", medium' = mem.get(mediumAt), mediumAt' = mediumAt, old' = old,
    term' = term, mem' = mem, job' = job, keepPeople, keepEnd,
  }

  action stutter = all { term' = term, mem' = mem, job' = job, keepMedium, keepPeople, keepEnd }

  action stepWith(rules: Rules): bool = {
    nondet t = TERMINALS.oneOf()
    any {
      { nondet r = RIGHTS.oneOf()
        nondet over = 0.to(MAX_SEQ - 1).oneOf()
        start(rules, t, r, over) },
      writeSecond(rules, t), show(rules, t), restart(t), reconcile(rules, t), breakMedium, startCopy, finishCopy, stutter,
      all { shown != Set(), nondet e = shown.oneOf() pass(e) },
      { nondet gone = Set(true, false).oneOf()
        nondet seen = Set(true, false).oneOf()
        nondet torn = Set(false, not(rules.durable)).oneOf()
        crash(rules, t, gone, seen, torn) },
      { nondet wrong = Set(false, not(rules.oldRemoved)).oneOf() moveMedium(rules, t, wrong) },
      { nondet answer = Set("通した", "通していない", "不明").oneOf() askLast(rules, t, answer) },
    }
  }
  action step = stepWith(DESIGN)

  // 通した人数から、別の人だったと決めた入場の件数を引くと、名簿の残り以下である。
  val neverMoreThanListed = RIGHTS.forall(r => {
    val mine = ENTRIES.filter(e => e.right == r and passed.get(e) > 0)
    mine.fold(0, (sum, e) => sum + passed.get(e)) - mine.filter(e => e.over != 0).map(e => e.over).size() <= 1
  })
  // 今すぐ閉場したときに、本部が取り込む記録。壊れて交換した媒体は、取り込む案だけで加わる。
  def collectable(rules: Rules): Set[Entry] =
    mem.get("main").union(mem.get("spare")).union(if (mediumState == "full") medium else Set()).union(if (rules.oldNotCollected) Set() else old)
  def onePerNumber(s: Set[Entry]): bool = s.forall(a => s.forall(b => a.seq == b.seq implies a == b))
  val oneEntryPerNumber = onePerNumber(collectable(DESIGN))
  val everyEntryKept = bothLost or ENTRIES.forall(e => passed.get(e) > 0 implies collectable(DESIGN).contains(e))

  // 前件に届く例
  action admit(t: str, r: str, e: Entry): bool = start(DESIGN, t, r, e.over).then(writeSecond(DESIGN, t)).then(show(DESIGN, t)).then(pass(e))
  action takeOver(answer: str): bool = moveMedium(DESIGN, "spare", false).then(reconcile(DESIGN, "spare")).then(askLast(DESIGN, "spare", answer))
  pure val A1: Entry = { seq: 1, right: "A", over: 0 }
  pure val B1: Entry = { seq: 1, right: "B", over: 0 }
  pure val B2: Entry = { seq: 2, right: "B", over: 0 }
  // 壊れずに二人が入り、端末と媒体の両方から取り込んでも二件のままである。
  run normalDayTest = init.then(admit("main", "A", A1)).then(admit("main", "B", B2)).expect(collectable(DESIGN) == Set(A1, B2))
  // FAIL-3 の図。媒体に書いた後、端末の中に書く前に止まる。予備の端末で、同じ番号のまま入れる。
  run crashBetweenWritesTest =
    init.then(start(DESIGN, "main", "A", 0)).then(crash(DESIGN, "main", false, false, false))
      .expect(medium == Set(A1) and mem.get("main") == Set())
      .then(takeOver("通していない")).then(pass(A1)).then(admit("spare", "B", B2))
      .expect(collectable(DESIGN) == Set(A1, B2))
  // 客甲を通した直後に壊れる。予備の端末は、同じ権利の紙の QR を拒む。
  run usedRightRefusedTest =
    init.then(admit("main", "A", A1)).then(crash(DESIGN, "main", true, false, false)).then(takeOver("通した")).then(start(DESIGN, "spare", "A", 0)).fail()
  // 先に入った A1 を別の人だったと決めて持ち主を入れ、端末が壊れる。決定も引き継がれ、同じ決定では、もう一人は入れない。
  run notHolderTest =
    init.then(admit("main", "A", A1)).then(admit("main", "A", { seq: 2, right: "A", over: 1 })).then(crash(DESIGN, "main", true, false, false)).then(takeOver("通した"))
      .expect(neverMoreThanListed and collectable(DESIGN) == Set(A1, { seq: 2, right: "A", over: 1 })).then(start(DESIGN, "spare", "A", 1)).fail()
  // 通したか分からなければ、もう一度は表示しない。
  run unknownNotShownTest =
    init.then(admit("main", "A", A1)).then(crash(DESIGN, "main", true, false, false)).then(takeOver("不明")).expect(shown == Set()).then(pass(A1)).fail()
  // 媒体に書いた直後に、媒体が壊れる。古い媒体の1番は客甲、新しい媒体の1番は客乙になる。古い媒体まで取り込むと、同じ番号が二件になる。
  run replacedMediumTest =
    init.then(start(DESIGN, "main", "A", 0)).then(breakMedium).then(startCopy).then(finishCopy).then(askLast(DESIGN, "main", "不明"))
      .then(admit("main", "B", B1)).expect(old == Set(A1) and collectable(DESIGN) == Set(B1))

  // 端末を替えた後で、媒体も替える。壊れる前の入場も、予備の端末の中にある。
  run bothReplacedInTurnTest =
    init.then(admit("main", "A", A1)).then(crash(DESIGN, "main", true, false, false)).then(takeOver("通した"))
      .then(breakMedium).then(startCopy).then(finishCopy).then(askLast(DESIGN, "spare", "通した")).then(admit("spare", "B", B2))
      .expect(collectable(DESIGN) == Set(A1, B2))
  // 写し終える前に端末も壊れたら、その媒体では再開できない。
  run halfCopyRefusedTest =
    init.then(admit("main", "A", A1)).then(breakMedium).then(startCopy).then(crash(DESIGN, "main", true, false, false)).expect(bothLost)
      .then(moveMedium(DESIGN, "spare", false)).fail()
  // 媒体を抜かれた端末が動き出しても、判定を始められない。
  run revivedWithoutMediumTest =
    init.then(crash(DESIGN, "main", false, false, false)).then(takeOver("通していない")).then(restart("main")).then(start(DESIGN, "main", "A", 0)).fail()
}
