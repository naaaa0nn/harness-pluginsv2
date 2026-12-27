// 入口の端末か媒体が、どの一歩の間に壊れても、同じ1回で二人を入れず、入場の記録を失わないか。設計の手順か保証を一つ外すと、どの順序で破れるかを示す。
// 状態、操作、捨てたもの、性質の意味は「端末と媒体の故障.qnt」と同じである。Rules の値を一つずつ変える。
// everyEntryKept と oneEntryPerNumber は、交換した媒体を除いて集めた記録で判定する。oneEntryPerNumberWithOld だけは、交換した媒体も含める。
//
//   quint verify "端末と媒体の故障_直す前.qnt" --backend=tlc --step=stepMemoryFirst --invariants oneEntryPerNumber
//     → 違反。端末の中へ先に書くと、媒体に無い一件が残り、予備の端末が同じ番号を別の人に付ける。
//   quint verify "端末と媒体の故障_直す前.qnt" --backend=tlc --step=stepShowAfterOne --invariants neverMoreThanListed
//     → 違反。媒体に書いただけで表示すると、その媒体が壊れた後、同じ権利でもう一人入れる。
//   quint verify "端末と媒体の故障_直す前.qnt" --backend=tlc --step=stepShowAfterOne --invariants everyEntryKept
//     → 違反。媒体に書いただけで表示すると、媒体が壊れた時、通した人の記録がどこにも無い。
//   quint verify "端末と媒体の故障_直す前.qnt" --backend=tlc --step=stepNoMedium --invariants neverMoreThanListed
//     → 違反。媒体の無い端末も表示すると、動き出した端末と予備の端末が、同じ1回で一人ずつ入れる。
//   quint verify "端末と媒体の故障_直す前.qnt" --backend=tlc --step=stepMorningListOnly --invariants neverMoreThanListed
//     → 違反。朝の名簿だけで再開すると、壊れる前に使った1回で、もう一人入れる。
//   quint verify "端末と媒体の故障_直す前.qnt" --backend=tlc --step=stepNotCopied --invariants neverMoreThanListed
//     → 違反。予備の端末が媒体の記録を中に写さないと、次に媒体を替えた時、端末を替える前の入場を忘れる。
//   quint verify "端末と媒体の故障_直す前.qnt" --backend=tlc --step=stepShowAgain --invariants neverMoreThanListed
//     → 違反。最後の一件を確かめずに再び表示すると、通した人の1回で、もう一人入れる。
//   quint verify "端末と媒体の故障_直す前.qnt" --backend=tlc --step=stepHalfCopy --invariants neverMoreThanListed
//     → 違反。写し終えていない媒体で再開すると、写していない入場を忘れる。
//   quint verify "端末と媒体の故障_直す前.qnt" --backend=tlc --step=stepOldMediumUsed --invariants neverMoreThanListed
//     → 違反。交換した古い媒体を予備の端末に挿すと、媒体を替えた後の入場を忘れる。
//   quint verify "端末と媒体の故障_直す前.qnt" --backend=tlc --step=step --invariants oneEntryPerNumberWithOld
//     → 違反。交換した古い媒体からも取り込むと、同じ番号に、入っていない人と入った人の二件が届く。
//   quint verify "端末と媒体の故障_直す前.qnt" --backend=tlc --step=stepCountedTwice --invariants neverMoreThanListed
//     → 違反。別の人だったと決めた同じ入場を、二度数えると、その一件を理由に二人を入れる。
//   quint verify "端末と媒体の故障_直す前.qnt" --backend=tlc --step=stepNotDurable --invariants neverMoreThanListed
//     → 違反。REQ-4。確定した記録が電源の断で消えると、通した人の1回で、もう一人入れる。
module terminal_failure_before {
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

  action stepMemoryFirst = stepWith({ ...DESIGN, mediumFirst: false })
  action stepShowAfterOne = stepWith({ ...DESIGN, bothBeforeShow: false })
  action stepNoMedium = stepWith({ ...DESIGN, mediumNeeded: false })
  action stepMorningListOnly = stepWith({ ...DESIGN, readsMedium: false })
  action stepNotCopied = stepWith({ ...DESIGN, copiesInside: false })
  action stepShowAgain = stepWith({ ...DESIGN, asksLast: false })
  action stepHalfCopy = stepWith({ ...DESIGN, fullCopyOnly: false })
  action stepOldMediumUsed = stepWith({ ...DESIGN, oldRemoved: false })
  action stepCountedTwice = stepWith({ ...DESIGN, countsOnce: false })
  action stepNotDurable = stepWith({ ...DESIGN, durable: false })
  // 操作は設計どおりにして、交換した媒体からも本部に取り込む。
  val oneEntryPerNumberWithOld = onePerNumber(collectable({ ...DESIGN, oldNotCollected: false }))
}
