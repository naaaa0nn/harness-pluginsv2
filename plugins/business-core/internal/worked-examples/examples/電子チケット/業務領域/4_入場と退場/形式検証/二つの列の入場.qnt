// 同じ入口の画面の列と紙の列で、残りを読んでから入場を確定するまでが重なっても、名簿の残りの回数まで、一人ずつだけ入るか（直した後）。
// 確かめる決まりと、性質の名前：
//   BDD-GATE-ADMISSION-006（永続化「この入口での残りと、中にいるか」が変わったら、確定の時点の値で判定し直す）
//       neverMoreThanListed、neverTwoAtOnce、neverTurnedAwayWithUsesLeft
//   状態不変条件1「この入口が入れた回数は、名簿の残りの回数以下である」（業務知識）    neverMoreThanListed
//   状態不変条件3「入っている人は、そのエリアの次の1回を使えない」（業務知識）        neverTwoAtOnce
//   遷移制約「成立した入場は、消さず、変えない」（業務知識）                          admissionsKept、everyEntryRecorded
//   入場の同一性「一つの入場の記録は、人が一人、一度入ったことだけを表す」（業務知識）、BDD-GATE-ADMISSION-026  oneRecordPerEntry
//
// 読む一歩（read）と、確定する一歩（confirm）を分ける。間に、もう一方の列の入場も、退場も、退場を補うことも起きる。
// 入口を通る一歩（letIn）は、確定の後に置く。端末は、いつ止まってもよい。
// 捨てたもの：時刻、係、ほかの入口、ほかの権利。券は一枚、権利は一つで、名簿の残りは1回か2回、発行した回数も同じとする。
// 片方の列に別の人がいて、顔を照らし損ねた場合も含む。ただし、その人が中にいる間に、本人が外で退場を補ってもらうことは、顔の誤りとして捨てた。
//
//   neverMoreThanListed          入った回数も、入場の記録の数も、名簿の残りの回数以下である
//   neverTwoAtOnce               同じ権利で、二人が同時に中にいない
//   everyEntryRecorded           入った人には、必ず入場の記録がある
//   oneRecordPerEntry            入場の記録の数は、入った回数と、通す途中か、答えが届かず外にいる人数の合計と同じである
//   admissionsKept               一度確定した入場の記録は、消えず、変わらない
//   neverTurnedAwayWithUsesLeft  確定の時点で残りがあり、記録でも外にいる人を、断ったことが無い
//
//   quint verify "二つの列の入場.qnt" --backend=tlc --invariants neverMoreThanListed neverTwoAtOnce everyEntryRecorded oneRecordPerEntry admissionsKept neverTurnedAwayWithUsesLeft → 違反なし
//   quint test "二つの列の入場.qnt"                                                       → 前件に届く例
module two_columns {
  pure val COLUMNS: Set[str] = Set("screen", "paper")
  type Seen = { stage: str, used: int, outAt: int }   // stage は "none"、"read"（読んで、まだ確定していない）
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
  // 確定する一歩。確定の時点の記録で判定し直す。読んだ値と違っていても、残りがあり外にいれば入れる。
  action confirm(c: str): bool = decide(c, mayEnter)
  action decide(c: str, ok: bool): bool = all {
    reading.get(c).stage == "read", reading' = reading.set(c, IDLE),
    log' = if (ok) log.append(c) else log, going' = if (ok) going + 1 else going,
    outAt' = outAt, handed' = handed, stopped' = stopped, inside' = inside, entered' = entered, keepRest,
    turnedAway' = (turnedAway or (not(ok) and mayEnter)),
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
  // 係が、入ってから外へ出た本人を見て、落ちた退場を補う。記録が残ったのに、まだ入っていない人には、補わない。使った1回は戻さない。
  action addExit = all {
    recordedInside, used < listed, inside == 0, going == 0, stopped == 0,
    outAt' = used, log' = log, handed' = handed, keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway,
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
  // 入場の精算に渡す。渡しても、記録は消さない。
  action handOver = all { handed < used, handed' = used, log' = log, outAt' = outAt, keepPeople, keepRest, reading' = reading, turnedAway' = turnedAway }

  action step = {
    nondet c = COLUMNS.oneOf()
    nondet kept = Set(true, false).oneOf()
    any { read(c), confirm(c), letIn, letInByRecord, leave(kept), addExit, halt, handOver }
  }

  val neverMoreThanListed = entered + going + stopped <= listed and used <= listed
  val neverTwoAtOnce = inside + going + stopped <= 1
  val everyEntryRecorded = entered <= used
  val oneRecordPerEntry = entered + going + stopped == used
  val admissionsKept = used >= length(was) and was.indices().forall(i => log[i] == was[i])
  val neverTurnedAwayWithUsesLeft = not(turnedAway)

  // 前件に届く例
  // BDD-GATE-ADMISSION-006：二つの列が、どちらも残り1回と読む。先に確定した画面の列だけが入る。
  run lastUseTest =
    initWith(1).then(read("screen")).then(read("paper")).then(confirm("screen")).expect(used == 1 and reading.get("paper").stage == "read")
      .then(confirm("paper")).expect(log == List("screen") and going == 1)
  // 残りが2回でも、先に確定した人が中にいる間は、もう一方の列から入れない。
  run stillInsideTest =
    initWith(2).then(read("screen")).then(read("paper")).then(confirm("screen")).then(letIn).then(confirm("paper")).expect(used == 1 and inside == 1)
  // 読んだ後に、一度入って出た記録が増えても、残りがあれば入れる。
  run changedButAllowedTest =
    initWith(2).then(read("screen")).then(read("paper")).then(confirm("screen")).then(letIn).then(leave(true)).then(confirm("paper")).then(letIn)
      .expect(used == 2 and entered == 2 and inside == 1)
  // 退場が落ちても、係が補えば、次の1回で入れる。使った1回は残る。
  run addExitTest =
    initWith(2).then(read("screen")).then(confirm("screen")).then(letIn).then(leave(false)).then(handOver).then(addExit).then(read("paper")).then(confirm("paper"))
      .expect(log == List("screen", "paper") and handed == 1)
  // BDD-GATE-ADMISSION-026：入場が確定した後、通す前に端末が止まる。残り1回だった人も、その記録で入れる。
  run haltAfterConfirmTest =
    initWith(1).then(read("screen")).then(confirm("screen")).then(halt).expect(entered == 0 and used == 1 and stopped == 1)
      .then(letInByRecord).expect(entered == 1 and used == 1 and inside == 1)
  // 残りがあっても、もう一度は記録できない。
  run neverRecordedTwiceTest =
    initWith(2).then(read("screen")).then(confirm("screen")).then(halt).then(any { read("screen"), read("paper"), addExit }).fail()
}
