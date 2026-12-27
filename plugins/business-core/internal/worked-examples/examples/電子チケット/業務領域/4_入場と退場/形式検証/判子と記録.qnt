// スタンプで、係が押した人だけが入り、払わずに入る人が増えたことに、人数計と入場の記録の差で気づけるか。
// 決まり：入場と退場の業務知識の「来場者が見せるもの」と、入場の集計の業務知識の「湯屋の人数の疑い」。
//   pressedOnly                  入った人は、係が押して「入れます」と出た人か、係が QR を読んで入れた人である
//   recordsWithinRights          記録の数が、権利の回数を超えない
//   eachFakeMovesTheGap          差 ＝ 払わずに入った人数 − 押されずに送られた記録の数 ＋ 人数計の数え違い
//   bigGapMeansFree              疑う時は、払わずに入った人がいる
//   enoughUnpaidShows            払わずに入った人数が、押されずに送られた記録の数を、数え違いの幅の2倍より多く上回れば、疑う
//   neverTurnedAwayWithUsesLeft  残りのある人を断らない
//   noFreeEntry、anyGapMeansFree、everyFreeShows、threeFreeShow は違反する。防げず、気づけない場合があることを示す
module stamp {
  pure val RIGHTS: Set[str] = Set("none", "once", "twice")
  pure val LISTED: str -> int = Map("none" -> 0, "once" -> 1, "twice" -> 2)
  pure val MOST: int = 4
  pure val SLACK: int = 1   // 数え違いの幅。ここまでの差は疑わない

  var used: str -> int      // 本部に残った入場の記録。スタンプでも QR でも残る
  var counter: int          // 人数計が示す人数
  var miscounted: int       // そのうち、人数計の数え違い
  var people: int           // 本当に入った人数
  var pressedIn: int        // そのうち、係が押した後に「入れます」と出た人数
  var qrIn: int             // そのうち、係が QR を読んで入れた人数
  var freeIn: int           // そのうち、作り替えた端末で、記録を残さずに入った人数
  var notPressed: int       // 押されずに送られた記録の数
  var wronglyTurnedAway: bool

  def records: int = RIGHTS.fold(0, (sum, r) => sum + used.get(r))
  def hasLeft(r: str): bool = used.get(r) < LISTED.get(r)
  // 人数の差。スタンプの入場も QR の入場も、合わせて比べる。
  def gap: int = counter - records
  def suspected: bool = gap > SLACK

  action init = all {
    used' = RIGHTS.mapBy(_ => 0), counter' = 0, miscounted' = 0, people' = 0, pressedIn' = 0, qrIn' = 0, freeIn' = 0, notPressed' = 0, wronglyTurnedAway' = false,
  }
  action keep = all { miscounted' = miscounted }

  // 係が押す。係は、押した後に「入れます」と出た人だけを入れる。online は、来場者の端末が通信できるか。
  // 正しい端末は、押されたら残りを本部に尋ね、残りがあれば、記録が残ってから「入れます」と出す。通信できなければ、係が QR を読む。
  // 作り替えた端末は、押されたら必ず「入れます」と出し、記録を送らない。
  action press(r: str, faked: bool, online: bool): bool = {
    val mayIn = hasLeft(r)
    val byStamp = not(faked) and mayIn and online
    val byQr = not(faked) and not(online) and mayIn
    val recorded = byQr or byStamp
    val enters = faked or byStamp or byQr
    all {
      people < MOST, keep,
      used' = if (recorded) used.setBy(r, n => n + 1) else used,
      people' = if (enters) people + 1 else people, counter' = if (enters) counter + 1 else counter,
      pressedIn' = if (faked or byStamp) pressedIn + 1 else pressedIn, qrIn' = if (byQr) qrIn + 1 else qrIn, freeIn' = if (faked) freeIn + 1 else freeIn, notPressed' = notPressed,
      wronglyTurnedAway' = (wronglyTurnedAway or (not(enters) and hasLeft(r))),
    }
  }
  // 「入れます」と出していても、押していない人は入れない。送られた記録は残り、本人の残りが減る。
  action sendUnpressed(r: str): bool = all {
    hasLeft(r), keep, used' = used.setBy(r, n => n + 1), notPressed' = notPressed + 1,
    people' = people, counter' = counter, pressedIn' = pressedIn, qrIn' = qrIn, freeIn' = freeIn, wronglyTurnedAway' = wronglyTurnedAway,
  }
  // 係が通っても、人数計は一人と数える。
  action miscount = all {
    miscounted < SLACK, miscounted' = miscounted + 1, counter' = counter + 1,
    used' = used, people' = people, pressedIn' = pressedIn, qrIn' = qrIn, freeIn' = freeIn, notPressed' = notPressed, wronglyTurnedAway' = wronglyTurnedAway,
  }
  // 二人が並んで通り、人数計が一人と数える。
  action undercount = all {
    miscounted > -SLACK, counter > 0, miscounted' = miscounted - 1, counter' = counter - 1,
    used' = used, people' = people, pressedIn' = pressedIn, qrIn' = qrIn, freeIn' = freeIn, notPressed' = notPressed, wronglyTurnedAway' = wronglyTurnedAway,
  }
  action step = {
    nondet r = RIGHTS.oneOf()
    nondet faked = Set(true, false).oneOf()
    nondet online = Set(true, false).oneOf()
    any { press(r, faked, online), sendUnpressed(r), miscount, undercount }
  }

  val pressedOnly = people == pressedIn + qrIn
  val recordsWithinRights = RIGHTS.forall(r => used.get(r) <= LISTED.get(r))
  val eachFakeMovesTheGap = gap == freeIn - notPressed + miscounted
  val bigGapMeansFree = suspected implies freeIn > 0
  val enoughUnpaidShows = freeIn - notPressed > 2 * SLACK implies suspected
  val neverTurnedAwayWithUsesLeft = not(wronglyTurnedAway)
  val noFreeEntry = freeIn == 0
  val anyGapMeansFree = gap > 0 implies freeIn > 0
  val everyFreeShows = freeIn > 0 implies gap > SLACK
  val threeFreeShow = freeIn >= 3 implies gap > SLACK

  // 場面に届いた例
  // 正しい端末は、残りの回数だけ入れる。
  run honestTest = init.then(press("once", false, true)).then(press("once", false, true)).expect(people == 1 and records == 1)
  // 端末が通信できなければ、QR で入れる。差は出ない。
  run offlineTest = init.then(press("once", false, false)).expect(people == 1 and qrIn == 1 and records == 1 and gap == 0)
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
