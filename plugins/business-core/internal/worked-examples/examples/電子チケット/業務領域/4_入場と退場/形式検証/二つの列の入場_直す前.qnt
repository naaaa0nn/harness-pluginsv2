// 同じ入口の画面の列と紙の列で、残りを読んでから入場を確定するまでが重なっても、名簿の残りの回数まで、一人ずつだけ入るか（直す前）。
// 記録、数、捨てたもの、性質の意味は「二つの列の入場.qnt」と同じである。確定の仕方だけが違う九つの案を並べる。
//
//   quint run "二つの列の入場_直す前.qnt" --step=stepAsRead --invariant=neverMoreThanListed
//     → 違反。BDD-GATE-ADMISSION-006。読んだ残りのまま確定すると、1回の権利で、同じ入口から二度入れる。
//   quint run "二つの列の入場_直す前.qnt" --step=stepAsRead --invariant=neverTwoAtOnce
//     → 違反。BDD-GATE-ADMISSION-006。読んだ残りのまま確定すると、二人が同時に中にいる。
//   quint run "二つの列の入場_直す前.qnt" --step=stepUsesOnly --invariant=neverTwoAtOnce
//     → 違反。残りだけを判定し直し、中にいるかを判定し直さないと、2回の権利で、二人が同時に入る。
//   quint run "二つの列の入場_直す前.qnt" --step=stepUsesOnly --invariant=neverMoreThanListed
//     → 違反なし。回数だけを見ていると、二人が同時に中にいることに気づけない。
//   quint run "二つの列の入場_直す前.qnt" --step=stepRejectIfChanged --invariant=neverTurnedAwayWithUsesLeft
//     → 違反。判定し直さず、読んだ値が変わったら断ると、一度出て残りのある人が入れない。
//   quint run "二つの列の入場_直す前.qnt" --step=stepEnterFirst --invariant=everyEntryRecorded
//     → 違反。人を入れてから記録すると、その間に端末が止まった時、入った人の記録が無い。
//   quint run "二つの列の入場_直す前.qnt" --step=stepGiveBack --invariant=admissionsKept
//     → 違反。遷移制約。退場を補う時に前の入場を消すと、成立した入場が無くなる。
//   quint run "二つの列の入場_直す前.qnt" --step=stepDeleteHanded --invariant=neverMoreThanListed
//     → 違反。遷移制約。その日のうちに、渡し終えた入場を消すと、使った回数を数えられず、残りより多く入れる。
//   quint run "二つの列の入場_直す前.qnt" --step=stepInsideOnly --invariant=neverMoreThanListed
//     → 違反。中にいるかだけを判定し直し、残りを判定し直さないと、一度出た後に、残りより多く入れる。
//   quint run "二つの列の入場_直す前.qnt" --step=stepHelpInside --invariant=neverTwoAtOnce
//     → 違反。外に立つ本人を確かめずに退場を補うと、中に人がいるまま、次の1回で入れる。
//   quint run "二つの列の入場_直す前.qnt" --step=stepRecordAgain --invariant=oneRecordPerEntry
//     → 違反。BDD-GATE-ADMISSION-026。記録が残ったのに入っていない人の退場を補い、もう一度記録すると、一度しか入っていない人の2回が使われる。
module two_columns_before {
  pure val COLUMNS: Set[str] = Set("screen", "paper")
  type Seen = { stage: str, used: int, outAt: int }   // stage は "none"、"read"（読んで、まだ確定していない）、"entered"（入れて、まだ記録していない）
  pure val IDLE: Seen = { stage: "none", used: 0, outAt: 0 }

  var listed: int            // 名簿の残りの回数。1なら退場を扱わない
  var log: List[str]         // 確定した入場の記録。並びが通し番号で、値は認証手段
  var outAt: int             // 最後の退場の時点で、何番までの入場があったか
  var handed: int            // 入場の精算に渡した入場の数
  var reading: str -> Seen   // 列ごとに、読んだ値
  var going: int             // 入場が確定し、まだ入口を通っていない人数
  var stopped: int           // 入場は確定したが、答えが届かず、入口の外にいる人数
  var inside: int            // 本当に中にいる人数
  var entered: int           // 本当に入った、のべ人数
  var turnedAway: bool       // 残りがあり、記録でも外にいるのに、断ったことがある
  var was: List[str]         // 一つ前の、入場の記録

  def used: int = length(log)
  // いま中にいるか。値としては残さず、最後の入場の後に退場があるかで求める。
  def recordedInside: bool = used > outAt
  def mayEnter: bool = used < listed and not(recordedInside)

  action init = { nondet n = Set(1, 2).oneOf() initWith(n) }
  action initWith(n: int): bool = all {
    listed' = n, log' = List(), outAt' = 0, handed' = 0, reading' = COLUMNS.mapBy(_ => IDLE), going' = 0, stopped' = 0, inside' = 0, entered' = 0, turnedAway' = false, was' = List(),
  }
  action keepRecords = all { log' = log, outAt' = outAt, handed' = handed }
  action keepPeople = all { going' = going, stopped' = stopped, inside' = inside, entered' = entered }
  action keepRest = all { listed' = listed, was' = log }
  // 読む一歩。残りがあり、記録では外にいれば、読んだ値を持って次へ進む。
  action read(c: str): bool = all {
    reading.get(c).stage == "none", mayEnter, reading' = reading.set(c, { stage: "read", used: used, outAt: outAt }),
    keepRecords, keepPeople, keepRest, turnedAway' = turnedAway,
  }
  action confirm(c: str, plan: str): bool = {
    val seen = reading.get(c)
    val ok =
      if (plan == "asRead") true
      else if (plan == "usesOnly") used < listed
      else if (plan == "insideOnly") not(recordedInside)
      else if (plan == "rejectIfChanged") seen.used == used and seen.outAt == outAt
      else mayEnter
    all {
      plan != "enterFirst", seen.stage == "read", reading' = reading.set(c, IDLE),
      log' = if (ok) log.append(c) else log, going' = if (ok) going + 1 else going,
      outAt' = outAt, handed' = handed, stopped' = stopped, inside' = inside, entered' = entered, keepRest, turnedAway' = (turnedAway or (not(ok) and mayEnter)),
    }
  }
  // 案4 だけが使う。先に人を入れ、後から記録する。
  action enterFirst(c: str): bool = all {
    reading.get(c).stage == "read", mayEnter, reading' = reading.set(c, reading.get(c).with("stage", "entered")),
    inside' = inside + 1, entered' = entered + 1, going' = going, stopped' = stopped, keepRecords, keepRest, turnedAway' = turnedAway,
  }
  action recordLater(c: str): bool = all {
    reading.get(c).stage == "entered", reading' = reading.set(c, IDLE), log' = log.append(c), outAt' = outAt, handed' = handed,
    keepPeople, keepRest, turnedAway' = turnedAway,
  }
  // 確定した人が、入口を通る。
  action letIn = all {
    going > 0, going' = going - 1, stopped' = stopped, inside' = inside + 1, entered' = entered + 1, keepRecords, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 中の一人が出る。退場は、残ることも、落ちることもある。1回の権利では扱わない。
  action leave(kept: bool): bool = all {
    inside > 0, kept implies listed >= 2, inside' = inside - 1, going' = going, stopped' = stopped, entered' = entered,
    outAt' = if (kept) used else outAt, log' = log, handed' = handed, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 案5 は、前の入場を消して、使わなかったことにする。
  action addExit(plan: str): bool = all {
    recordedInside, used < listed, plan != "helpInside" implies inside == 0, going == 0, plan != "recordAgain" implies stopped == 0,
    log' = if (plan == "giveBack") log.slice(0, used - 1) else log, outAt' = if (plan == "giveBack") used - 1 else used,
    handed' = handed, going' = going, stopped' = 0, inside' = inside, entered' = entered, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 記録が残ったのに入っていない人を、係が、その記録で通す。もう一度は記録しない。
  action letInByRecord = all {
    stopped > 0, stopped' = stopped - 1, going' = going, inside' = inside + 1, entered' = entered + 1,
    keepRecords, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  // 端末が止まる。確定した記録は残り、読んだ値と、通す前の人への答えは失われる。
  action halt = all {
    reading' = COLUMNS.mapBy(_ => IDLE), going' = 0, stopped' = stopped + going, inside' = inside, entered' = entered, keepRecords, keepRest, turnedAway' = turnedAway,
  }
  // 案6 は、渡し終えた入場を消す。
  action handOver(plan: str): bool = all {
    handed < used, handed' = if (plan == "deleteHanded") 0 else used, log' = if (plan == "deleteHanded") List() else log,
    outAt' = if (plan == "deleteHanded") 0 else outAt, keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway,
  }
  action actions(plan: str): bool = {
    nondet c = COLUMNS.oneOf()
    nondet kept = Set(true, false).oneOf()
    any {
      read(c), confirm(c, plan), all { plan == "enterFirst", enterFirst(c) }, recordLater(c), letIn, letInByRecord, leave(kept), addExit(plan), halt, handOver(plan),
    }
  }
  action step = stepAsRead
  // 案1：読んだ時の判定のまま確定する。
  action stepAsRead = actions("asRead")
  // 案2：残りだけを判定し直す。
  action stepUsesOnly = actions("usesOnly")
  // 案3：読んだ値が変わっていたら、判定し直さずに断る。
  action stepRejectIfChanged = actions("rejectIfChanged")
  // 案4：人を入れてから、入場を記録する。
  action stepEnterFirst = actions("enterFirst")
  // 案5：退場を補う時に、前の入場を消す。
  action stepGiveBack = actions("giveBack")
  // 案6：入場の精算に渡した入場を、その日のうちに消す。
  action stepDeleteHanded = actions("deleteHanded")
  // 案7：中にいるかだけを判定し直す。
  action stepInsideOnly = actions("insideOnly")
  // 案9：記録が残ったのに入っていない人の退場を補い、もう一度記録して入れる。
  action stepRecordAgain = actions("recordAgain")
  // 案8：外に立つ本人を確かめずに、退場を補う。
  action stepHelpInside = actions("helpInside")

  val neverMoreThanListed = entered + going + stopped <= listed and used <= listed
  val neverTwoAtOnce = inside + going + stopped <= 1
  val everyEntryRecorded = entered <= used
  val oneRecordPerEntry = entered + going + stopped == used
  val admissionsKept = used >= length(was) and was.indices().forall(i => log[i] == was[i])
  val neverTurnedAwayWithUsesLeft = not(turnedAway)
}
