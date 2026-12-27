// 一つの入口の画面の列と紙の列に、同じ持ち主の券が重なって出ても、残りの回数まで入り、記録が一件ずつ残るか。
// 入れる条件は、持ち主本人であることと、残りが1回以上あることの二つだけである。中にいるかは見ない。
// 決まり：入場と退場の業務知識の「人を入れる」「運営が探して入れる」「同一性」「遷移制約」と、永続化の「残りの回数まで入れる」。
//   neverMoreThanListed          窓口係が決めた入場を除いて、記録が、名簿の残りを超えない
//   holderWithinListed           持ち主が本当に入った回数が、名簿の残りを超えない
//   holderCanAlwaysEnter         使っていない1回がある持ち主には、いつでも入る道がある
//   onlyHolderWhenFacesRight     端末が顔を取り違えなければ、入るのは持ち主だけで、中にいるのも一人までである
//   everyEntryRecorded           入った人には、みな記録がある
//   oneRecordPerEntry            一人が一度入ることに、記録がちょうど一件ある
//   admissionsKept               確定した記録が、閉場の後の消去まで、消えず、変わらない
//   keptUntilReceived            受領確認を得るまで、端末から消えない
//   neverTurnedAwayWithUsesLeft  確定の時点で残りがある人を断らない
//   neverStranded                記録が残ったのにまだ入っていない人を断らない
module two_columns {
  pure val COLUMNS: Set[str] = Set("screen", "paper")
  pure val RIGHTS: Set[str] = Set("first", "second")   // 同じ持ち主の、二枚の券の権利
  // 試す範囲。取り違えられた別の人が、窓口係の決めた記録で通るたびに、窓口係はもう一件決められるので、記録の件数を限る。
  pure val MOST: int = 6
  // holder は持ち主。other は、券の写しを持つ人。何人いてもよい。端末が顔を取り違える時だけ、登録写真と一致する
  pure val PEOPLE: Set[str] = Set("holder", "other")
  type Entry = { right: str, who: str, desk: bool }     // desk は、残りが無くても窓口係が決めて入れた入場
  type Seen = { stage: str, entry: Entry }
  pure val IDLE: Seen = { stage: "none", entry: { right: "first", who: "none", desk: false } }

  var listed: str -> int             // 名簿の残りの回数
  var mistakes: bool                 // 端末が、別の人の顔を、登録写真と一致すると取り違えることがあるか
  var log: List[Entry]               // 端末にある入場の記録。並びが通し番号。who は確かめるための値で、端末は知らない
  var handed: int                    // 入場の集計から受領確認を得た入場の数
  var reading: str -> Seen           // 列ごとに、読んだ値
  var going: List[Entry]             // 入場が確定し、まだ入口を通っていない人
  var stopped: List[Entry]           // 入場は確定したが、答えが届かず、入口の外にいる人
  var inside: str -> int             // 本当に中にいる人数
  var entered: (str, str) -> int     // 人と権利ごとの、本当に入ったのべ人数
  var turnedAway: bool               // 残りがあるのに、断ったことがある
  var stranded: bool                 // 記録が残ったのにまだ入っていない人を、断ったことがある
  var closed: bool                   // 閉場した
  var cleared: bool                  // 閉場の後、端末の記録を消した
  var confirmed: int                 // 確定した入場の、のべ数
  var was: List[Entry]               // 一つ前の、端末の記録

  def countIf(l: List[Entry], f: (Entry) => bool): int = l.foldl(0, (n, e) => if (f(e)) n + 1 else n)
  def has(l: List[Entry], who: str): bool = countIf(l, e => e.who == who) > 0
  def dropAt(l: List[Entry], i: int): List[Entry] = l.slice(0, i).concat(l.slice(i + 1, length(l)))
  def used: int = length(log)
  // この入口での残り。どの列で入っても、同じ残りから引く。窓口係が決めた入場は、もう残りが無いので、引くものが無い。
  def usesOf(r: str): int = countIf(log, e => e.right == r and not(e.desk))
  def hasLeft(r: str): bool = usesOf(r) < listed.get(r)
  // その人が入った回数。確定して、まだ通っていない分を含む。
  def tookPart(who: str, r: str): int = entered.get((who, r)) + countIf(going.concat(stopped), e => e.who == who and e.right == r)
  // 残りが無い持ち主を、窓口係が入れてよいか。先に別の人が本当に入った分だけ、認める。まだ通っていない記録があれば、その記録で通す。
  def deskMayAdmit(r: str): bool = countIf(log, e => e.right == r and e.desk) < entered.get(("other", r))
  def faceMatches(who: str): bool = who == "holder" or mistakes
  // 持ち主は一人なので、中にも、入口を通る途中にも、もう一つの列にもいない時だけ、ここに立てる。
  def standsOutside(who: str, c: str): bool =
    who == "holder" implies inside.get(who) == 0 and not(has(going, who)) and COLUMNS.forall(x => x != c implies reading.get(x).entry.who != who)

  action init = {
    nondet n = Set((1, 0), (2, 0), (1, 1)).oneOf()   // 1回の券、2回の券、1回の券を二枚
    nondet m = Set(true, false).oneOf()
    initWith(n._1, n._2, m)
  }
  action initWith(a: int, b: int, m: bool): bool = all {
    listed' = Map("first" -> a, "second" -> b), mistakes' = m, log' = List(), handed' = 0, reading' = COLUMNS.mapBy(_ => IDLE), going' = List(), stopped' = List(),
    inside' = PEOPLE.mapBy(_ => 0), entered' = tuples(PEOPLE, RIGHTS).mapBy(_ => 0), turnedAway' = false, stranded' = false, closed' = false, cleared' = false, confirmed' = 0, was' = List(),
  }
  action keepRecords = all { log' = log, handed' = handed, confirmed' = confirmed, cleared' = cleared }
  action keepPeople = all { going' = going, stopped' = stopped, inside' = inside, entered' = entered }
  action keepRest = all { listed' = listed, mistakes' = mistakes, was' = log, closed' = closed, stranded' = stranded }

  // 読む一歩。顔が登録写真と一致し、残りがあれば、読んだ値を持って次へ進む。残りが無い持ち主は、窓口係が決めれば進む。
  // 記録が残ったのにまだ入っていないと係が答えた人は、読み直さず、その記録で通す。
  action read(c: str, who: str, r: str, desk: bool): bool = all {
    not(closed), reading.get(c).stage == "none", faceMatches(who), standsOutside(who, c), not(has(stopped, who)),
    if (desk) who == "holder" and not(hasLeft(r)) and deskMayAdmit(r) else hasLeft(r),
    reading' = reading.set(c, { stage: "read", entry: { right: r, who: who, desk: desk } }),
    keepRecords, keepPeople, keepRest, turnedAway' = turnedAway,
  }
  // 確定する一歩。確定の時点の記録で判定し直す。読んだ値と違っていても、残りがあれば入れる。
  action confirm(c: str): bool = {
    val seen = reading.get(c)
    val ok = seen.entry.desk or hasLeft(seen.entry.right)
    all {
      seen.stage == "read", ok implies confirmed < MOST, reading' = reading.set(c, IDLE),
      log' = if (ok) log.append(seen.entry) else log, going' = if (ok) going.append(seen.entry) else going, confirmed' = if (ok) confirmed + 1 else confirmed,
      handed' = handed, cleared' = cleared, stopped' = stopped, inside' = inside, entered' = entered, keepRest,
      turnedAway' = (turnedAway or (not(ok) and hasLeft(seen.entry.right))),
    }
  }
  // 確定した人が、入口を通る。
  action letIn = all {
    length(going) > 0, going' = going.tail(), stopped' = stopped,
    inside' = inside.setBy(going.head().who, n => n + 1), entered' = entered.setBy((going.head().who, going.head().right), n => n + 1),
    keepRecords, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 中の持ち主が出る。止めず、記録もしない。別の人が出たかは、どの判定にも関わらないので、写さない。
  action leave = all {
    inside.get("holder") > 0, inside' = inside.setBy("holder", n => n - 1), going' = going, stopped' = stopped, entered' = entered,
    keepRecords, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 記録が残ったのにまだ入っていない人が、もう一度見せる。係が「まだ通していない」と答えた記録で通す。もう一度は記録しない。
  // だれが見せて残った記録かは見分けられないので、登録写真と一致した人を、その記録で通す。
  action letInByRecord(who: str, i: int): bool = all {
    i < length(stopped), faceMatches(who), standsOutside(who, "none"), stopped' = dropAt(stopped, i), going' = going, keepRecords,
    inside' = inside.setBy(who, n => n + 1), entered' = entered.setBy((who, stopped[i].right), n => n + 1),
    keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 途中で手が止まる。確定した記録は残り、読んだ値と、通す前の人への答えは失われる。
  action halt = all {
    or { length(going) > 0, COLUMNS.exists(c => reading.get(c).stage != "none") },
    reading' = COLUMNS.mapBy(_ => IDLE), going' = List(), stopped' = stopped.concat(going), inside' = inside, entered' = entered,
    keepRecords, keepRest, turnedAway' = turnedAway,
  }
  // 入場の集計に渡し、受領確認を得る。渡しても、閉場までは消さない。
  action handOver = all {
    not(cleared), handed < used, handed' = used, log' = log,
    confirmed' = confirmed, cleared' = cleared, keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 閉場する。この後は、だれも入れない。
  action close = all {
    not(closed), length(going) == 0, closed' = true, reading' = COLUMNS.mapBy(_ => IDLE), keepRecords, keepPeople, turnedAway' = turnedAway, listed' = listed, mistakes' = mistakes, was' = log, stranded' = stranded,
  }
  // 閉場の後、すべての受領確認を得てから、端末の記録を消す。
  action clear = all {
    closed, not(cleared), used > 0, handed == used, cleared' = true, log' = List(), handed' = handed, confirmed' = confirmed,
    keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway,
  }

  action step = {
    nondet c = COLUMNS.oneOf()
    nondet r = RIGHTS.oneOf()
    nondet who = PEOPLE.oneOf()
    nondet desk = Set(true, false).oneOf()
    nondet i = Set(0, 1, 2).oneOf()
    any {
      read(c, who, r, desk), confirm(c), letIn, letInByRecord(who, i), leave, halt, handOver, close, clear,
    }
  }

  val neverMoreThanListed = RIGHTS.forall(r => usesOf(r) <= listed.get(r))
  val holderWithinListed = RIGHTS.forall(r => tookPart("holder", r) <= listed.get(r))
  val holderCanAlwaysEnter = closed or RIGHTS.forall(r => tookPart("holder", r) < listed.get(r) implies hasLeft(r) or deskMayAdmit(r) or countIf(going.concat(stopped), e => e.right == r) > 0)
  val onlyHolderWhenFacesRight = mistakes or (RIGHTS.forall(r => entered.get(("other", r)) == 0) and inside.get("holder") + length(going) <= 1)
  val everyEntryRecorded = cleared or RIGHTS.forall(r => PEOPLE.fold(0, (n, w) => n + entered.get((w, r))) <= countIf(log, e => e.right == r))
  val oneRecordPerEntry = cleared or RIGHTS.forall(r => PEOPLE.fold(0, (n, w) => n + tookPart(w, r)) == countIf(log, e => e.right == r))
  val admissionsKept = cleared or (used >= length(was) and was.indices().forall(i => log[i] == was[i]))
  val keptUntilReceived = if (cleared) handed == confirmed else used == confirmed
  val neverTurnedAwayWithUsesLeft = not(turnedAway)
  val neverStranded = not(stranded)

  // 場面に届いた例
  // BDD-GATE-ADMISSION-006：二つの列が、どちらも残り1回と読む。先に確定した画面の列だけが入る。
  run lastUseTest =
    initWith(1, 0, true).then(read("screen", "holder", "first", false)).then(read("paper", "other", "first", false)).then(confirm("screen")).expect(used == 1 and reading.get("paper").stage == "read")
      .then(confirm("paper")).expect(used == 1 and length(going) == 1)
  // 一度出た持ち主は、出た記録が無くても、残りの1回で入れる。
  run comesBackTest =
    initWith(2, 0, false).then(read("screen", "holder", "first", false)).then(confirm("screen")).then(letIn).then(leave).then(read("paper", "holder", "first", false)).then(confirm("paper")).then(letIn)
      .expect(used == 2 and inside.get("holder") == 1)
  // 二枚の1回の券を持つ人は、出た後に、二枚めで入れる。
  run twoTicketsTest =
    initWith(1, 1, false).then(read("screen", "holder", "first", false)).then(confirm("screen")).then(letIn).then(leave).then(read("paper", "holder", "second", false)).then(confirm("paper")).then(letIn)
      .expect(used == 2 and inside.get("holder") == 1)
  // 端末が取り違えなければ、券の写しを持つ別の人は、残りがあっても入れない。
  run copyTest = initWith(2, 0, false).then(read("paper", "other", "first", false)).fail()
  // 端末が取り違えると、2回の券で、持ち主と別の人が同時に中にいることがある。入るのは、残りの回数までである。
  run mistakenTogetherTest =
    initWith(2, 0, true).then(read("screen", "holder", "first", false)).then(confirm("screen")).then(letIn).then(read("paper", "other", "first", false)).then(confirm("paper")).then(letIn)
      .expect(used == 2 and inside.get("holder") == 1 and inside.get("other") == 1).then(read("paper", "other", "first", false)).fail()
  // BDD-GATE-ADMISSION-028：別の人に先に入られて残りが無い持ち主を、窓口係が決めて入れる。先の記録も残る。
  run otherFirstTest =
    initWith(1, 0, true).then(read("screen", "other", "first", false)).then(confirm("screen")).then(letIn).expect(not(hasLeft("first"))).then(read("screen", "holder", "first", true)).then(confirm("screen")).then(letIn)
      .expect(used == 2 and inside.get("holder") == 1 and not(deskMayAdmit("first")))
  // 窓口係が残り1回と読んだ後、別の列が先に使う。窓口係は、決め直して入れる。
  run deskRaceTest =
    initWith(1, 0, true).then(read("screen", "holder", "first", false)).then(read("paper", "other", "first", false)).then(confirm("paper")).then(confirm("screen")).expect(used == 1)
      .then(letIn).then(read("screen", "holder", "first", true)).then(confirm("screen")).expect(used == 2 and length(going) == 1)
  // BDD-GATE-ADMISSION-026：入場が確定した後、通す前に手が止まる。残り1回だった人も、その記録で入れる。
  run haltAfterConfirmTest =
    initWith(1, 0, false).then(read("screen", "holder", "first", false)).then(confirm("screen")).then(halt).expect(entered.get(("holder", "first")) == 0 and used == 1 and has(stopped, "holder"))
      .then(letInByRecord("holder", 0)).expect(entered.get(("holder", "first")) == 1 and used == 1 and inside.get("holder") == 1)
  // 残りがあっても、もう一度は記録できない。
  run neverRecordedTwiceTest =
    initWith(2, 0, false).then(read("screen", "holder", "first", false)).then(confirm("screen")).then(halt).then(any { read("screen", "holder", "first", false), read("paper", "holder", "first", false) }).fail()
  // 別の人と持ち主の記録が、続けて残った。どちらの記録で通しても、一人に一件のままである。
  run bothStoppedTest =
    initWith(2, 0, true).then(read("screen", "other", "first", false)).then(read("paper", "holder", "first", false)).then(confirm("screen")).then(confirm("paper")).then(halt).expect(length(stopped) == 2)
      .then(letInByRecord("holder", 0)).then(letInByRecord("other", 0)).expect(used == 2 and length(stopped) == 0)
  // 閉場し、受領確認を得てから消す。
  run clearTest =
    initWith(1, 0, false).then(read("screen", "holder", "first", false)).then(confirm("screen")).then(letIn).then(close).expect(handed == 0).then(handOver).then(clear).expect(cleared and handed == 1 and confirmed == 1)
}
