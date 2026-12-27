// 二つの列の入場.qnt の決まりを、一つずつ変える。plan が、変えた決まりの名前である。変えない plan は asAgreed で、今の決まりと同じに動く。
// 性質の意味は、二つの列の入場.qnt と同じである。どの plan でどの性質が落ちるかは、検証の記録.md にある。
module two_columns_before {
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
  var handed: int            // 入場の精算から受領確認を得た入場の数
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
  var plan: str              // 変えた決まり

  def count(l: List[Entry], r: str): int = l.foldl(0, (n, e) => if (e.right == r) n + 1 else n)
  def has(l: List[Entry], who: str): bool = l.foldl(false, (b, e) => b or e.who == who)
  def without(l: List[Entry], who: str): List[Entry] = l.foldl(List(), (k, e) => if (e.who == who) k else k.append(e))
  def used: int = length(log)
  // いま中にいるか。値としては残さず、最後の入場の後に退場があるかで求める。券ごとでなく、持ち主ごとに見る。
  def recordedInside: bool = used > outAt
  def insideFor(r: str): bool = if (plan == "insidePerTicket") log.indices().exists(i => i >= outAt and log[i].right == r) else recordedInside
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
    nondet p = PLANS.oneOf()
    initWith(a, b, p)
  }
  action initWith(a: int, b: int, p: str): bool = all {
    listed' = Map("first" -> a, "second" -> b), log' = List(), outAt' = 0, handed' = 0, reading' = COLUMNS.mapBy(_ => IDLE), going' = List(), stopped' = List(),
    inside' = PEOPLE.mapBy(_ => 0), entered' = RIGHTS.mapBy(_ => 0), turnedAway' = false, stranded' = false, closed' = false, cleared' = false, confirmed' = 0, was' = List(), plan' = p,
  }
  action keepRecords = all { log' = log, outAt' = outAt, handed' = handed, confirmed' = confirmed, cleared' = cleared }
  action keepPeople = all { going' = going, stopped' = stopped, inside' = inside, entered' = entered }
  action keepRest = all { listed' = listed, was' = log, closed' = closed, stranded' = stranded, plan' = plan }

  // 読む一歩。残りがあり、記録では外にいれば、読んだ値を持って次へ進む。
  action read(c: str, who: str, r: str): bool = all {
    not(closed), reading.get(c).stage == "none", standsOutside(who, c), (plan == "recordAgain" or not(has(stopped, who))), mayEnter(r),
    reading' = reading.set(c, { stage: "read", entry: { right: r, who: who }, used: used, outAt: outAt }),
    keepRecords, keepPeople, keepRest, turnedAway' = turnedAway,
  }
  // 確定する一歩。確定の時点の記録で判定し直す。読んだ値と違っていても、残りがあり外にいれば入れる。
  action confirm(c: str): bool = {
    val seen = reading.get(c)
    val ok =
      if (plan == "asRead") true
      else if (plan == "usesOnly") hasLeft(seen.entry.right)
      else if (plan == "insideOnly") not(recordedInside)
      else if (plan == "rejectIfChanged") seen.used == used and seen.outAt == outAt
      else mayEnter(seen.entry.right)
    all {
      seen.stage == "read", plan != "enterFirst", reading' = reading.set(c, IDLE),
      log' = if (ok) log.append(seen.entry) else log, going' = if (ok) going.append(seen.entry) else going, confirmed' = if (ok) confirmed + 1 else confirmed,
      outAt' = outAt, handed' = handed, cleared' = cleared, stopped' = (if (ok and plan == "recordAgain") without(stopped, seen.entry.who) else stopped), inside' = inside, entered' = entered, keepRest,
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
    inside.get(who) > 0, kept implies (plan == "exitOfAnyone" and used > 0 or isLast(who)) and (plan == "exitForOnce" or listed.get(log[used - 1].right) >= 2),
    inside' = inside.setBy(who, n => n - 1), going' = going, stopped' = stopped, entered' = entered,
    outAt' = if (kept) used else outAt, log' = log, handed' = handed, confirmed' = confirmed, cleared' = cleared, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 係が、最後の入場で入ってから外へ出た人を見て、落ちた退場を補う。記録が残ったのにまだ入っていない人には、補わない。使った1回は戻さない。
  action addExit(who: str): bool = all {
    not(closed), recordedInside, plan == "helpWithoutUses" or RIGHTS.exists(r => hasLeft(r)),
    (plan == "helpByRegisteredPhoto" and who == "holder" or isLast(who) and inside.get(who) == 0), standsOutside(who, "none"), not(has(going, who)), (plan == "recordAgain" or not(has(stopped, who))),
    outAt' = (if (plan == "giveBack") used - 1 else used), log' = (if (plan == "giveBack") log.slice(0, used - 1) else log),
    handed' = handed, confirmed' = confirmed, cleared' = cleared, going' = going, stopped' = stopped, inside' = inside, entered' = entered,
    keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 記録が残ったのにまだ入っていない人が、もう一度見せる。係が、その記録で通す。もう一度は記録しない。
  action letInByRecord(who: str): bool = all {
    has(stopped, who), isLast(who), recordedInside, stopped' = without(stopped, who), going' = going, keepRecords,
    inside' = inside.setBy(who, n => n + 1), entered' = entered.setBy(log[used - 1].right, n => n + 1),
    keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 端末が止まる。確定した記録は残り、読んだ値と、通す前の人への答えは失われる。
  action halt = all {
    reading' = COLUMNS.mapBy(_ => IDLE), going' = List(), stopped' = stopped.concat(going), inside' = inside, entered' = entered,
    if (plan == "haltLosesLast" and used > 0) all { log' = log.slice(0, used - 1), outAt' = outAt, handed' = handed, confirmed' = confirmed, cleared' = cleared }
    else if (plan == "replaceEmpty") all { log' = List(), outAt' = 0, handed' = 0, confirmed' = confirmed, cleared' = cleared }
    else keepRecords, keepRest, turnedAway' = turnedAway,
  }
  // 入場の精算に渡し、受領確認を得る。渡しても、閉場までは消さない。
  action handOver = all {
    not(cleared), handed < used, handed' = (if (plan == "deleteHanded") 0 else used), log' = (if (plan == "deleteHanded") List() else log), outAt' = (if (plan == "deleteHanded") 0 else outAt),
    confirmed' = confirmed, cleared' = cleared, keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 閉場する。この後は、だれも入れない。
  action close = all {
    not(closed), length(going) == 0, closed' = true, reading' = COLUMNS.mapBy(_ => IDLE), keepRecords, keepPeople, turnedAway' = turnedAway, listed' = listed, was' = log, stranded' = stranded, plan' = plan,
  }
  // 閉場の後、すべての受領確認を得てから、端末の記録を消す。
  action clear = all {
    closed, not(cleared), used > 0, (plan == "clearUnreceived" or handed == used), cleared' = true, log' = List(), outAt' = 0, handed' = handed, confirmed' = confirmed,
    keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 人を入れてから、入場を記録する。
  action enterFirst(c: str): bool = all {
    plan == "enterFirst", reading.get(c).stage == "read", mayEnter(reading.get(c).entry.right), reading' = reading.set(c, reading.get(c).with("stage", "entered")),
    inside' = inside.setBy(reading.get(c).entry.who, n => n + 1), entered' = entered.setBy(reading.get(c).entry.right, n => n + 1), going' = going, stopped' = stopped,
    keepRecords, keepRest, turnedAway' = turnedAway,
  }
  action recordLater(c: str): bool = all {
    reading.get(c).stage == "entered", reading' = reading.set(c, IDLE), log' = log.append(reading.get(c).entry), confirmed' = confirmed + 1, outAt' = outAt, handed' = handed, cleared' = cleared,
    keepPeople, keepRest, turnedAway' = turnedAway,
  }
  // 中にいる別の来場者が、出る時に、この持ち主の券の写しを見せる。
  action passerShowsCopy = all {
    plan == "exitOfAnyone", used > 0, outAt' = used, log' = log, handed' = handed, confirmed' = confirmed, cleared' = cleared, keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 一度入って出た人を、まだ入っていないと見て、前の記録で通す。
  action passAgain(who: str): bool = all {
    plan == "passAgain", not(closed), recordedInside, isLast(who), inside.get(who) == 0, standsOutside(who, "none"), not(has(going, who)), not(has(stopped, who)),
    inside' = inside.setBy(who, n => n + 1), entered' = entered.setBy(log[used - 1].right, n => n + 1), going' = going, stopped' = stopped,
    keepRecords, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // まだ入っていない持ち主の記録で、券の写しを持つ別の人を通す。
  action passOther = all {
    plan == "recordForAnyone", has(stopped, "holder"), inside' = inside.setBy("other", n => n + 1), entered' = entered.setBy(log[used - 1].right, n => n + 1),
    going' = going, stopped' = stopped, keepRecords, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // まだ入っていない人を、残りが無いか、中にいるとして断る。
  action refuseStopped(who: str): bool = all {
    plan == "refuseStopped", has(stopped, who), stranded' = true, listed' = listed, was' = log, closed' = closed, plan' = plan, keepRecords, keepPeople, reading' = reading, turnedAway' = turnedAway,
  }
  // 渡した記録を、書き換える。
  action rewrite = all {
    plan == "rewrite", handed > 0, log' = log.replaceAt(0, { right: log[0].right, who: "none" }), outAt' = outAt, handed' = handed, confirmed' = confirmed, cleared' = cleared,
    keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway,
  }

  action step = {
    nondet c = COLUMNS.oneOf()
    nondet r = RIGHTS.oneOf()
    nondet who = PEOPLE.oneOf()
    nondet kept = Set(true, false).oneOf()
    any {
      read(c, who, r), confirm(c), letIn, letInByRecord(who), leave(who, kept), addExit(who), halt, handOver, close, clear,
      enterFirst(c), recordLater(c), passerShowsCopy, passAgain(who), passOther, refuseStopped(who), rewrite,
    }
  }

  val neverMoreThanListed = RIGHTS.forall(r => count(log, r) <= listed.get(r) and entered.get(r) + count(going, r) + count(stopped, r) <= listed.get(r))
  val neverTwoAtOnce = inside.get("holder") + inside.get("other") + length(going) + length(stopped) <= 1
  val neverTwoInside = inside.get("holder") + inside.get("other") + length(going) <= 1
  val everyEntryRecorded = cleared or RIGHTS.forall(r => entered.get(r) <= count(log, r) + COLUMNS.filter(c => reading.get(c).stage == "entered" and reading.get(c).entry.right == r).size())
  val oneRecordPerEntry = cleared or RIGHTS.forall(r => entered.get(r) + count(going, r) + count(stopped, r) == count(log, r))
  val admissionsKept = cleared or (used >= length(was) and was.indices().forall(i => log[i] == was[i]))
  val keptUntilReceived = if (cleared) handed == confirmed else used == confirmed
  val neverTurnedAwayWithUsesLeft = not(turnedAway)
  val neverStranded = not(stranded)

  // 変えた決まり。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "asRead", "usesOnly", "insideOnly", "rejectIfChanged", "insidePerTicket", "helpByRegisteredPhoto", "helpWithoutUses", "exitOfAnyone", "exitForOnce", "enterFirst", "giveBack", "deleteHanded", "clearUnreceived", "rewrite", "recordAgain", "passAgain", "recordForAnyone", "refuseStopped", "haltLosesLast", "replaceEmpty")
  action stepAsAgreed = all { plan == "asAgreed", step }                             // 決まりを変えない。どの性質も通る
  action stepAsRead = all { plan == "asRead", step }                                 // 読んだ時の判定のまま確定する
  action stepUsesOnly = all { plan == "usesOnly", step }                             // 残りだけを判定し直す
  action stepInsideOnly = all { plan == "insideOnly", step }                         // 中にいるかだけを判定し直す
  action stepRejectIfChanged = all { plan == "rejectIfChanged", step }               // 読んだ値が変わっていたら、判定し直さずに断る
  action stepInsidePerTicket = all { plan == "insidePerTicket", step }               // 中にいるかを、持ち主ごとでなく、券ごとに見る
  action stepHelpByRegisteredPhoto = all { plan == "helpByRegisteredPhoto", step }   // 登録写真だけを照らし、最後の入場で入った人かを見ずに、退場を補う
  action stepHelpWithoutUses = all { plan == "helpWithoutUses", step }               // 残りが無い人にも、退場を補う
  action stepExitOfAnyone = all { plan == "exitOfAnyone", step }                     // 券を見せれば、だれが出ても、持ち主の退場として記録する
  action stepExitForOnce = all { plan == "exitForOnce", step }                       // 1回の権利でも、退場を記録する
  action stepEnterFirst = all { plan == "enterFirst", step }                         // 人を入れてから、入場を記録する
  action stepGiveBack = all { plan == "giveBack", step }                             // 退場を補う時に、前の入場を消す
  action stepDeleteHanded = all { plan == "deleteHanded", step }                     // 渡した入場を、その日のうちに消す
  action stepClearUnreceived = all { plan == "clearUnreceived", step }               // 閉場の後、受領確認を待たずに消す
  action stepRewrite = all { plan == "rewrite", step }                               // 渡した入場を、書き換える
  action stepRecordAgain = all { plan == "recordAgain", step }                       // 記録が残ったのに入っていない人の退場を補い、もう一度記録する
  action stepPassAgain = all { plan == "passAgain", step }                           // 入って出た人を、まだ入っていないと見て、前の記録で通す
  action stepRecordForAnyone = all { plan == "recordForAnyone", step }               // まだ入っていない持ち主の記録で、別の人を通す
  action stepRefuseStopped = all { plan == "refuseStopped", step }                   // 記録が残ったのに入っていない人を、断る
  action stepHaltLosesLast = all { plan == "haltLosesLast", step }                   // 端末が止まると、最後の記録が失われる
  action stepReplaceEmpty = all { plan == "replaceEmpty", step }                     // 壊れた端末を、記録を引き継がない端末に替えて、入れるのを再開する
}
