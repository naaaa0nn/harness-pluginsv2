// 一つの入口の画面の列と紙の列に、同じ持ち主の券が重なって出ても、残りの回数まで、一人ずつ入り、記録が一件ずつ残るか。
// 決まり：入場と退場の業務知識の「人を入れる」「退場する」「退場を補う」「遷移制約」と、永続化の「残りの回数まで、中にいない人だけを入れる」。
//   neverMoreThanListed          記録も、本当に入った人数も、名簿の残りを超えない
//   neverTwoAtOnce               中にいる人、通る途中の人、記録が残って外にいる人を合わせて、一人までである
//   neverTwoInside               中にいる人と通る途中の人を合わせて、一人までである
//   everyEntryRecorded           入った人には、みな記録がある
//   oneRecordPerEntry            一人が一度入ることに、記録がちょうど一件ある
//   admissionsKept               確定した記録が、閉場の後の消去まで、消えず、変わらない
//   keptUntilReceived            受領確認を得るまで、端末から消えない
//   neverTurnedAwayWithUsesLeft  確定の時点で残りがあり、記録でも外にいる人を断らない
//   neverStranded                記録が残ったのにまだ入っていない人を断らない
module two_columns {
  pure val COLUMNS: Set[str] = Set("screen", "paper")
  pure val RIGHTS: Set[str] = Set("first", "second")   // 同じ持ち主の、二枚の券の権利
  // holder は持ち主。other は、券の写しを持ち、端末が登録写真と一致すると取り違える人。何人いてもよい
  pure val PEOPLE: Set[str] = Set("holder", "other")
  type Entry = { right: str, who: str }                 // who は、入場時の顔写真に写った人
  type Seen = { stage: str, entry: Entry, used: int, outAt: int }
  pure val NOBODY: Entry = { right: "first", who: "none" }
  pure val IDLE: Seen = { stage: "none", entry: NOBODY, used: 0, outAt: 0 }

  var listed: str -> int     // 名簿の残りの回数。発行した回数も同じ
  var log: List[Entry]       // 端末にある入場の記録。並びが通し番号
  var outAt: int             // 最後の退場の時点で、何番までの入場があったか
  var handed: int            // 入場の集計から受領確認を得た入場の数
  var reading: str -> Seen   // 列ごとに、読んだ値
  var going: List[Entry]     // 入場が確定し、まだ入口を通っていない人
  var stopped: List[Entry]   // 入場は確定したが、答えが届かず、入口の外にいる人
  var inside: str -> int     // 本当に中にいる人数
  var entered: str -> int    // 権利ごとの、本当に入ったのべ人数
  var turnedAway: bool       // 残りがあり、記録でも外にいるのに、断ったことがある
  var stranded: bool         // 記録が残ったのにまだ入っていない人を、断ったことがある
  var closed: bool           // 閉場した
  var cleared: bool          // 閉場の後、端末の記録を消した
  var confirmed: int         // 確定した入場の、のべ数
  var was: List[Entry]       // 一つ前の、端末の記録

  def count(l: List[Entry], r: str): int = l.foldl(0, (n, e) => if (e.right == r) n + 1 else n)
  def has(l: List[Entry], who: str): bool = l.foldl(false, (b, e) => b or e.who == who)
  def without(l: List[Entry], who: str): List[Entry] = l.foldl(List(), (k, e) => if (e.who == who) k else k.append(e))
  def used: int = length(log)
  // いま中にいるか。値としては残さず、最後の入場の後に退場があるかで求める。券ごとでなく、持ち主ごとに見る。
  def recordedInside: bool = used > outAt
  def insideFor(r: str): bool = recordedInside
  def hasLeft(r: str): bool = count(log, r) < listed.get(r)
  def mayEnter(r: str): bool = hasLeft(r) and not(insideFor(r))
  // 最後の入場で入った人か。端末が、目の前の人の顔を、その入場の顔写真と照らす。
  def isLast(who: str): bool = used > 0 and log[used - 1].who == who
  // 持ち主は一人なので、中にも、入口を通る途中にも、もう一つの列にもいない時だけ、ここに立てる。
  def standsOutside(who: str, c: str): bool =
    who == "holder" implies inside.get(who) == 0 and not(has(going, who)) and COLUMNS.forall(x => x != c implies reading.get(x).entry.who != who)

  action init = {
    nondet a = Set(1, 2).oneOf()
    nondet b = Set(0, 1).oneOf()
    initWith(a, b)
  }
  action initWith(a: int, b: int): bool = all {
    listed' = Map("first" -> a, "second" -> b), log' = List(), outAt' = 0, handed' = 0, reading' = COLUMNS.mapBy(_ => IDLE), going' = List(), stopped' = List(),
    inside' = PEOPLE.mapBy(_ => 0), entered' = RIGHTS.mapBy(_ => 0), turnedAway' = false, stranded' = false, closed' = false, cleared' = false, confirmed' = 0, was' = List(),
  }
  action keepRecords = all { log' = log, outAt' = outAt, handed' = handed, confirmed' = confirmed, cleared' = cleared }
  action keepPeople = all { going' = going, stopped' = stopped, inside' = inside, entered' = entered }
  action keepRest = all { listed' = listed, was' = log, closed' = closed, stranded' = stranded }

  // 読む一歩。残りがあり、記録では外にいれば、読んだ値を持って次へ進む。
  action read(c: str, who: str, r: str): bool = all {
    not(closed), reading.get(c).stage == "none", standsOutside(who, c), not(has(stopped, who)), mayEnter(r),
    reading' = reading.set(c, { stage: "read", entry: { right: r, who: who }, used: used, outAt: outAt }),
    keepRecords, keepPeople, keepRest, turnedAway' = turnedAway,
  }
  // 確定する一歩。確定の時点の記録で判定し直す。読んだ値と違っていても、残りがあり外にいれば入れる。
  action confirm(c: str): bool = {
    val seen = reading.get(c)
    val ok = mayEnter(seen.entry.right)
    all {
      seen.stage == "read", reading' = reading.set(c, IDLE),
      log' = if (ok) log.append(seen.entry) else log, going' = if (ok) going.append(seen.entry) else going, confirmed' = if (ok) confirmed + 1 else confirmed,
      outAt' = outAt, handed' = handed, cleared' = cleared, stopped' = stopped, inside' = inside, entered' = entered, keepRest,
      turnedAway' = (turnedAway or (not(ok) and mayEnter(seen.entry.right))),
    }
  }
  // 確定した人が、入口を通る。
  action letIn = all {
    length(going) > 0, going' = going.tail(), stopped' = stopped,
    inside' = inside.setBy(going.head().who, n => n + 1), entered' = entered.setBy(going.head().right, n => n + 1),
    keepRecords, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 中の一人が出る。止めない。記録するのは、最後の入場で入った人が出た時だけで、落ちることもある。1回の権利では扱わない。
  action leave(who: str, kept: bool): bool = all {
    inside.get(who) > 0, kept implies isLast(who) and listed.get(log[used - 1].right) >= 2,
    inside' = inside.setBy(who, n => n - 1), going' = going, stopped' = stopped, entered' = entered,
    outAt' = if (kept) used else outAt, log' = log, handed' = handed, confirmed' = confirmed, cleared' = cleared, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 係が、最後の入場で入ってから外へ出た人を見て、落ちた退場を補う。記録が残ったのにまだ入っていない人には、補わない。使った1回は戻さない。
  action addExit(who: str): bool = all {
    not(closed), recordedInside, RIGHTS.exists(r => hasLeft(r)),
    isLast(who) and inside.get(who) == 0, standsOutside(who, "none"), not(has(going, who)), not(has(stopped, who)),
    outAt' = used, log' = log,
    handed' = handed, confirmed' = confirmed, cleared' = cleared, going' = going, stopped' = stopped, inside' = inside, entered' = entered,
    keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 記録が残ったのにまだ入っていない人が、もう一度見せる。係が、その記録で通す。もう一度は記録しない。
  action letInByRecord(who: str): bool = all {
    has(stopped, who), isLast(who), recordedInside, stopped' = without(stopped, who), going' = going, keepRecords,
    inside' = inside.setBy(who, n => n + 1), entered' = entered.setBy(log[used - 1].right, n => n + 1),
    keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 途中で手が止まる。確定した記録は残り、読んだ値と、通す前の人への答えは失われる。
  action halt = all {
    reading' = COLUMNS.mapBy(_ => IDLE), going' = List(), stopped' = stopped.concat(going), inside' = inside, entered' = entered,
    keepRecords, keepRest, turnedAway' = turnedAway,
  }
  // 入場の集計に渡し、受領確認を得る。渡しても、閉場までは消さない。
  action handOver = all {
    not(cleared), handed < used, handed' = used, log' = log, outAt' = outAt,
    confirmed' = confirmed, cleared' = cleared, keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 閉場する。この後は、だれも入れない。
  action close = all {
    not(closed), length(going) == 0, closed' = true, reading' = COLUMNS.mapBy(_ => IDLE), keepRecords, keepPeople, turnedAway' = turnedAway, listed' = listed, was' = log, stranded' = stranded,
  }
  // 閉場の後、すべての受領確認を得てから、端末の記録を消す。
  action clear = all {
    closed, not(cleared), used > 0, handed == used, cleared' = true, log' = List(), outAt' = 0, handed' = handed, confirmed' = confirmed,
    keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway,
  }

  action step = {
    nondet c = COLUMNS.oneOf()
    nondet r = RIGHTS.oneOf()
    nondet who = PEOPLE.oneOf()
    nondet kept = Set(true, false).oneOf()
    any {
      read(c, who, r), confirm(c), letIn, letInByRecord(who), leave(who, kept), addExit(who), halt, handOver, close, clear,
    }
  }

  val neverMoreThanListed = RIGHTS.forall(r => count(log, r) <= listed.get(r) and entered.get(r) + count(going, r) + count(stopped, r) <= listed.get(r))
  val neverTwoAtOnce = inside.get("holder") + inside.get("other") + length(going) + length(stopped) <= 1
  val neverTwoInside = inside.get("holder") + inside.get("other") + length(going) <= 1
  val everyEntryRecorded = cleared or RIGHTS.forall(r => entered.get(r) <= count(log, r))
  val oneRecordPerEntry = cleared or RIGHTS.forall(r => entered.get(r) + count(going, r) + count(stopped, r) == count(log, r))
  val admissionsKept = cleared or (used >= length(was) and was.indices().forall(i => log[i] == was[i]))
  val keptUntilReceived = if (cleared) handed == confirmed else used == confirmed
  val neverTurnedAwayWithUsesLeft = not(turnedAway)
  val neverStranded = not(stranded)

  // 場面に届いた例
  // BDD-GATE-ADMISSION-006：二つの列が、どちらも残り1回と読む。先に確定した画面の列だけが入る。
  run lastUseTest =
    initWith(1, 0).then(read("screen", "holder", "first")).then(read("paper", "other", "first")).then(confirm("screen")).expect(used == 1 and reading.get("paper").stage == "read")
      .then(confirm("paper")).expect(used == 1 and length(going) == 1)
  // 残りが2回でも、先に確定した人が中にいる間は、もう一方の列から入れない。
  run stillInsideTest =
    initWith(2, 0).then(read("screen", "holder", "first")).then(read("paper", "other", "first")).then(confirm("screen")).then(letIn).then(confirm("paper")).expect(used == 1 and inside.get("holder") == 1)
  // 同じ持ち主の二枚めの券でも、中にいる間は入れない。
  run secondTicketTest =
    initWith(1, 1).then(read("screen", "holder", "first")).then(confirm("screen")).then(letIn).expect(hasLeft("second")).then(read("paper", "other", "second")).fail()
  // 二枚の1回の券では、退場を記録しない。二枚めは、係が退場を補って入れる。
  run twoTicketsTest =
    initWith(1, 1).then(read("screen", "holder", "first")).then(confirm("screen")).then(letIn).then(leave("holder", false)).then(addExit("holder")).then(read("paper", "holder", "second")).then(confirm("paper")).then(letIn)
      .expect(used == 2 and inside.get("holder") == 1)
  // 読んだ後に、一度入って出た記録が増えても、残りがあれば入れる。
  run changedButAllowedTest =
    initWith(2, 0).then(read("screen", "holder", "first")).then(read("paper", "other", "first")).then(confirm("screen")).then(letIn).then(leave("holder", true)).then(confirm("paper")).then(letIn)
      .expect(used == 2 and entered.get("first") == 2 and inside.get("other") == 1)
  // 退場が落ちても、係が補えば、次の1回で入れる。使った1回は残る。
  run addExitTest =
    initWith(2, 0).then(read("screen", "holder", "first")).then(confirm("screen")).then(letIn).then(leave("holder", false)).then(handOver).then(addExit("holder")).then(read("paper", "holder", "first")).then(confirm("paper"))
      .expect(used == 2 and handed == 1)
  // 別の人が先に入って中にいる間は、外に立つ持ち主の退場を補えない。先の入場は、窓口係が決める（別の人が先に入った時.qnt）。
  run otherInsideTest =
    initWith(2, 0).then(read("screen", "other", "first")).then(confirm("screen")).then(letIn).expect(recordedInside and hasLeft("first")).then(any { addExit("holder"), read("paper", "holder", "first") }).fail()
  // BDD-GATE-ADMISSION-026：入場が確定した後、通す前に手が止まる。残り1回だった人も、その記録で入れる。
  run haltAfterConfirmTest =
    initWith(1, 0).then(read("screen", "holder", "first")).then(confirm("screen")).then(halt).expect(entered.get("first") == 0 and used == 1 and has(stopped, "holder"))
      .then(letInByRecord("holder")).expect(entered.get("first") == 1 and used == 1 and inside.get("holder") == 1)
  // 残りがあっても、もう一度は記録できない。
  run neverRecordedTwiceTest =
    initWith(2, 0).then(read("screen", "holder", "first")).then(confirm("screen")).then(halt).then(any { read("screen", "holder", "first"), read("paper", "holder", "first"), addExit("holder") }).fail()
  // 閉場し、受領確認を得てから消す。
  run clearTest =
    initWith(1, 0).then(read("screen", "holder", "first")).then(confirm("screen")).then(letIn).then(close).expect(handed == 0).then(handOver).then(clear).expect(cleared and handed == 1 and confirmed == 1)
}
