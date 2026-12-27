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
  type Seen = { stage: str, entry: Entry, used: int }
  pure val IDLE: Seen = { stage: "none", entry: { right: "first", who: "none", desk: false }, used: 0 }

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
  var plan: str                      // 変えた決まり。初めに一つ選び、変えない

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
  def deskMayAdmit(r: str): bool = plan != "deskRefuses" and (plan == "deskAnyTimes" or countIf(log, e => e.right == r and e.desk) < (if (plan == "deskBeforePassed") tookPart("other", r) else entered.get(("other", r))))
  def faceMatches(who: str): bool = who == "holder" or mistakes
  // 持ち主は一人なので、中にも、入口を通る途中にも、もう一つの列にもいない時だけ、ここに立てる。
  def standsOutside(who: str, c: str): bool =
    who == "holder" implies inside.get(who) == 0 and not(has(going, who)) and COLUMNS.forall(x => x != c implies reading.get(x).entry.who != who)

  action init = {
    nondet n = Set((1, 0), (2, 0), (1, 1)).oneOf()   // 1回の券、2回の券、1回の券を二枚
    nondet m = Set(true, false).oneOf()
    nondet p = PLANS.oneOf()
    initWith(n._1, n._2, m, p)
  }
  action initWith(a: int, b: int, m: bool, p: str): bool = all {
    listed' = Map("first" -> a, "second" -> b), mistakes' = m, log' = List(), handed' = 0, reading' = COLUMNS.mapBy(_ => IDLE), going' = List(), stopped' = List(),
    inside' = PEOPLE.mapBy(_ => 0), entered' = tuples(PEOPLE, RIGHTS).mapBy(_ => 0), turnedAway' = false, stranded' = false, closed' = false, cleared' = false, confirmed' = 0, was' = List(), plan' = p,
  }
  action keepRecords = all { log' = log, handed' = handed, confirmed' = confirmed, cleared' = cleared }
  action keepPeople = all { going' = going, stopped' = stopped, inside' = inside, entered' = entered }
  action keepRest = all { listed' = listed, mistakes' = mistakes, was' = log, closed' = closed, stranded' = stranded, plan' = plan }

  // 読む一歩。顔が登録写真と一致し、残りがあれば、読んだ値を持って次へ進む。残りが無い持ち主は、窓口係が決めれば進む。
  // 記録が残ったのにまだ入っていないと係が答えた人は、読み直さず、その記録で通す。
  action read(c: str, who: str, r: str, desk: bool): bool = all {
    not(closed), reading.get(c).stage == "none", faceMatches(who), standsOutside(who, c), (plan == "recordAgain" or not(has(stopped, who))),
    if (desk) who == "holder" and not(hasLeft(r)) and deskMayAdmit(r) else hasLeft(r),
    reading' = reading.set(c, { stage: "read", entry: { right: r, who: who, desk: desk }, used: used }),
    keepRecords, keepPeople, keepRest, turnedAway' = turnedAway,
  }
  // 確定する一歩。確定の時点の記録で判定し直す。読んだ値と違っていても、残りがあれば入れる。
  action confirm(c: str): bool = {
    val seen = reading.get(c)
    val ok = if (plan == "asRead") true else if (plan == "rejectIfChanged") seen.used == used else seen.entry.desk or hasLeft(seen.entry.right)
    all {
      seen.stage == "read", ok implies confirmed < MOST, plan != "enterFirst", reading' = reading.set(c, IDLE),
      log' = if (ok) log.append(seen.entry) else log, going' = if (ok) going.append(seen.entry) else going, confirmed' = if (ok) confirmed + 1 else confirmed,
      handed' = handed, cleared' = cleared, stopped' = (if (ok and plan == "recordAgain") stopped.select(e => e.who != seen.entry.who) else stopped), inside' = inside, entered' = entered, keepRest,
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
    i < length(stopped), (plan == "recordForAnyone" or faceMatches(who)), standsOutside(who, "none"), stopped' = (if (plan == "recordTwice") stopped else dropAt(stopped, i)), going' = going, keepRecords,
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
    not(cleared), handed < used, handed' = (if (plan == "deleteHanded") 0 else used), log' = (if (plan == "deleteHanded") List() else log),
    confirmed' = confirmed, cleared' = cleared, keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 閉場する。この後は、だれも入れない。
  action close = all {
    not(closed), length(going) == 0, closed' = true, reading' = COLUMNS.mapBy(_ => IDLE), keepRecords, keepPeople, turnedAway' = turnedAway, listed' = listed, mistakes' = mistakes, was' = log, stranded' = stranded, plan' = plan,
  }
  // 閉場の後、すべての受領確認を得てから、端末の記録を消す。
  action clear = all {
    closed, not(cleared), used > 0, (plan == "clearUnreceived" or handed == used), cleared' = true, log' = List(), handed' = handed, confirmed' = confirmed,
    keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 人を入れてから、入場を記録する。
  action enterFirst(c: str): bool = all {
    plan == "enterFirst", reading.get(c).stage == "read", hasLeft(reading.get(c).entry.right), reading' = reading.set(c, reading.get(c).with("stage", "entered")),
    inside' = inside.setBy(reading.get(c).entry.who, n => n + 1), entered' = entered.setBy((reading.get(c).entry.who, reading.get(c).entry.right), n => n + 1), going' = going, stopped' = stopped,
    keepRecords, keepRest, turnedAway' = turnedAway,
  }
  action recordLater(c: str): bool = all {
    reading.get(c).stage == "entered", reading' = reading.set(c, IDLE), log' = log.append(reading.get(c).entry), confirmed' = confirmed + 1, handed' = handed, cleared' = cleared,
    keepPeople, keepRest, turnedAway' = turnedAway,
  }
  // まだ入っていない人を、残りが無いとして断る。
  action refuseStopped(who: str): bool = all {
    plan == "refuseStopped", has(stopped, who), stranded' = true, listed' = listed, mistakes' = mistakes, was' = log, closed' = closed, plan' = plan, keepRecords, keepPeople, reading' = reading, turnedAway' = turnedAway,
  }
  // 渡した記録を、書き換える。
  action rewrite = all {
    plan == "rewrite", handed > 0, log' = log.replaceAt(0, log[0].with("who", "none")), handed' = handed, confirmed' = confirmed, cleared' = cleared,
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
      enterFirst(c), recordLater(c), refuseStopped(who), rewrite,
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

  // 変えた決まり。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "asRead", "rejectIfChanged", "deskRefuses", "deskAnyTimes", "deskBeforePassed", "enterFirst", "deleteHanded", "clearUnreceived", "rewrite", "recordAgain", "recordForAnyone", "recordTwice", "refuseStopped")
  action stepAsAgreed = all { plan == "asAgreed", step }                 // 決まりを変えない。どの性質も通る
  action stepAsRead = all { plan == "asRead", step }                     // 読んだ時の判定のまま確定する
  action stepRejectIfChanged = all { plan == "rejectIfChanged", step }   // 読んだ値が変わっていたら、判定し直さずに断る
  action stepDeskRefuses = all { plan == "deskRefuses", step }           // 残りが無ければ、窓口係が持ち主と認めても入れない
  action stepDeskAnyTimes = all { plan == "deskAnyTimes", step }         // 先に入ったのが本人でも、窓口係が、残りの無い人を入れる
  action stepDeskBeforePassed = all { plan == "deskBeforePassed", step } // まだ通っていない記録があるのに、窓口係が、もう一件記録して入れる
  action stepEnterFirst = all { plan == "enterFirst", step }             // 人を入れてから、入場を記録する
  action stepDeleteHanded = all { plan == "deleteHanded", step }         // 渡した入場を、その日のうちに消す
  action stepClearUnreceived = all { plan == "clearUnreceived", step }   // 閉場の後、受領確認を待たずに消す
  action stepRewrite = all { plan == "rewrite", step }                   // 渡した入場を、書き換える
  action stepRecordAgain = all { plan == "recordAgain", step }           // 記録が残ったのに入っていない人を、もう一度記録して入れる
  action stepRecordForAnyone = all { plan == "recordForAnyone", step }   // まだ入っていない持ち主の記録で、顔を確かめずに通す
  action stepRecordTwice = all { plan == "recordTwice", step }           // もう通した記録で、また通す
  action stepRefuseStopped = all { plan == "refuseStopped", step }       // 記録が残ったのに入っていない人を、断る
}
