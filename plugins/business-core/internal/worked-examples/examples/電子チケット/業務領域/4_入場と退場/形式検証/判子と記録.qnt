// 来場者の端末が判定するスタンプで、係が押した人だけが入り、払わずに入る人が増えたことに、全体の数で気づけるか（直した後）。
// 確かめる決まりと、性質の名前：
//   前提「来場者が見せるもの」（入場と退場の業務知識。係が押したことを条件にする）    pressedOnly、neverTurnedAwayWithUsesLeft
//   「残りの回数」（入場の精算の業務知識。スタンプでは本部が残りを数える）            recordsWithinRights
//   「湯屋の人数の疑い」（入場の精算の業務知識）                                    eachFakeMovesTheGap、bigGapMeansFree
//
// 捨てたもの：時刻、入口の数、QR。権利は、無いもの（none）、1回のもの（once）、2回のもの（twice）の三つ、入る人は4人までである。
// 人数計は、多いほうにも少ないほうにも、1人まで狂う。二人が並んで通れば、一人と数えるからである。業務の決まりの2%を、ここでは1人とした。
// 端末は、三通りにふるまう。
//   正しい端末は、押されたら残りを本部に尋ね、残りがあれば、記録が残ってから「入れます」と出す。
//   作り替えた端末は、押されたら必ず「入れます」と出し、記録を送らない。
//   押されていない端末が、記録だけを送ることもある。
//
// **払わずに入る人は、直した後も防げず、一件ずつは見分けられない。** 調べるのは、全体の数で気づけるかだけである。
//
//   pressedOnly                 入った人は、みな係が押した人である
//   recordsWithinRights         記録の数は、権利の回数を超えない
//   eachFakeMovesTheGap         人数の差 ＝ 払わずに入った人数 − 押されずに送られた記録の数 ＋ 人数計の数え違い
//   bigGapMeansFree             人数の差が、数え違いの幅を超えていれば、払わずに入った人がいる
//   neverTurnedAwayWithUsesLeft 通信できるのに、残りがある人を断ったことが無い
//   noFreeEntry                 払わずに入った人がいない
//   anyGapMeansFree             人数の差が1人でもあれば、払わずに入った人がいる
//   everyFreeShows              払わずに入った人が1人でもいれば、疑う
//
//   quint verify "判子と記録.qnt" --backend=tlc --invariants pressedOnly recordsWithinRights eachFakeMovesTheGap bigGapMeansFree neverTurnedAwayWithUsesLeft → 違反なし
//   quint verify "判子と記録.qnt" --backend=tlc --invariants noFreeEntry     → 違反。作り替えた端末は、その場では見分けられない
//   quint verify "判子と記録.qnt" --backend=tlc --invariants anyGapMeansFree → 違反。小さな差は、人数計の数え違いと区別できない
//   quint verify "判子と記録.qnt" --backend=tlc --invariants everyFreeShows  → 違反。数え違いの幅に収まる人数には、気づけない
//   quint test "判子と記録.qnt"                                             → 前件に届く例
module stamp {
  pure val RIGHTS: Set[str] = Set("none", "once", "twice")
  pure val LISTED: str -> int = Map("none" -> 0, "once" -> 1, "twice" -> 2)
  pure val MOST: int = 4
  pure val SLACK: int = 1   // 数え違いの幅。ここまでの差は疑わない

  var used: str -> int      // 本部に残った、スタンプの入場の記録
  var counter: int          // 人数計が示す人数
  var miscounted: int       // そのうち、人数計の数え違い
  var people: int           // 本当に入った人数
  var pressedIn: int        // そのうち、係が押した人数
  var freeIn: int           // そのうち、作り替えた端末で、記録を残さずに入った人数
  var notPressed: int       // 押されずに送られた記録の数
  var wronglyTurnedAway: bool

  def records: int = RIGHTS.fold(0, (sum, r) => sum + used.get(r))
  def hasLeft(r: str): bool = used.get(r) < LISTED.get(r)

  action init = all {
    used' = RIGHTS.mapBy(_ => 0), counter' = 0, miscounted' = 0, people' = 0, pressedIn' = 0, freeIn' = 0, notPressed' = 0, wronglyTurnedAway' = false,
  }
  def gap: int = counter - records

  // 係が押す。係は、押した後に「入れます」と出た人だけを入れる。
  action press(r: str, faked: bool, online: bool): bool = {
    val ok = not(faked) and online and hasLeft(r)
    val enters = faked or ok
    all {
      people < MOST,
      used' = if (ok) used.setBy(r, n => n + 1) else used,
      people' = if (enters) people + 1 else people, pressedIn' = if (enters) pressedIn + 1 else pressedIn,
      counter' = if (enters) counter + 1 else counter, freeIn' = if (faked) freeIn + 1 else freeIn, notPressed' = notPressed, miscounted' = miscounted,
      // 通信できない端末の人は、QR で入れるので、断ったことにしない。
      wronglyTurnedAway' = (wronglyTurnedAway or (not(enters) and online and hasLeft(r))),
    }
  }
  // 「入れます」と出していても、押していない人は入れない。送られた記録は残り、本人の残りが減る。
  action sendUnpressed(r: str): bool = all {
    hasLeft(r), used' = used.setBy(r, n => n + 1), notPressed' = notPressed + 1,
    people' = people, pressedIn' = pressedIn, counter' = counter, miscounted' = miscounted, freeIn' = freeIn, wronglyTurnedAway' = wronglyTurnedAway,
  }
  // 係が通っても、人数計は一人と数える。
  action miscount = all {
    miscounted < SLACK, miscounted' = miscounted + 1, counter' = counter + 1,
    used' = used, people' = people, pressedIn' = pressedIn, freeIn' = freeIn, notPressed' = notPressed, wronglyTurnedAway' = wronglyTurnedAway,
  }
  // 二人が並んで通り、人数計が一人と数える。
  action undercount = all {
    miscounted > -SLACK, counter > 0, miscounted' = miscounted - 1, counter' = counter - 1,
    used' = used, people' = people, pressedIn' = pressedIn, freeIn' = freeIn, notPressed' = notPressed, wronglyTurnedAway' = wronglyTurnedAway,
  }
  action step = {
    nondet r = RIGHTS.oneOf()
    nondet faked = Set(true, false).oneOf()
    nondet online = Set(true, false).oneOf()
    any { press(r, faked, online), sendUnpressed(r), miscount, undercount }
  }

  val pressedOnly = people == pressedIn
  val eachFakeMovesTheGap = gap == freeIn - notPressed + miscounted
  val bigGapMeansFree = gap > SLACK implies freeIn > 0
  val neverTurnedAwayWithUsesLeft = not(wronglyTurnedAway)
  val recordsWithinRights = RIGHTS.forall(r => used.get(r) <= LISTED.get(r))
  val noFreeEntry = freeIn == 0
  val anyGapMeansFree = gap > 0 implies freeIn > 0
  val everyFreeShows = freeIn > 0 implies gap > SLACK

  // 前件に届く例
  // 正しい端末は、残りの回数だけ入れる。
  run honestTest = init.then(press("once", false, true)).then(press("once", false, true)).expect(people == 1 and records == 1)
  // 作り替えた端末で一人入るたびに、差が1増える。二人入れば、疑える。
  run fakedTest =
    init.then(press("once", false, true)).then(press("none", true, true)).expect(people == 2 and gap == 1).then(press("none", true, true)).expect(gap > SLACK)
  // 誰も払わずに入っていなくても、人数計が狂えば差が出る。
  run miscountTest = init.then(press("once", false, true)).then(miscount).expect(gap == 1 and freeIn == 0)
  // 払わずに入った人がいても、人数計が少なく数えれば、差が出ない。
  run undercountTest = init.then(press("none", true, true)).then(undercount).expect(freeIn == 1 and gap == 0)
  // 押されずに記録だけを送っても、入れない。
  run unpressedTest = init.then(sendUnpressed("once")).expect(people == 0 and gap == -1)
}
