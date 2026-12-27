// 判子と記録.qnt の決まりを、一つずつ変える。plan が、変えた決まりの名前である。変えない plan は asAgreed で、今の決まりと同じに動く。
// 性質の意味は、判子と記録.qnt と同じである。どの plan でどの性質が落ちるかは、検証の記録.md にある。
module stamp_before {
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
  var plan: str             // 変えた決まり

  def records: int = RIGHTS.fold(0, (sum, r) => sum + used.get(r))
  def hasLeft(r: str): bool = used.get(r) < LISTED.get(r)
  // 人数の差。スタンプの入場も QR の入場も、合わせて比べる。
  def gap: int = counter - records + (if (plan == "stampOnly") qrIn else 0)
  def suspected: bool = (if (plan == "compareIssued") records > 3 else gap > SLACK)

  action init = all {
    nondet p = PLANS.oneOf() plan' = p,
    used' = RIGHTS.mapBy(_ => 0), counter' = 0, miscounted' = 0, people' = 0, pressedIn' = 0, qrIn' = 0, freeIn' = 0, notPressed' = 0, wronglyTurnedAway' = false,
  }
  action keep = all { miscounted' = miscounted, plan' = plan }

  // 係が押す。係は、押した後に「入れます」と出た人だけを入れる。online は、来場者の端末が通信できるか。
  // 正しい端末は、押されたら残りを本部に尋ね、残りがあれば、記録が残ってから「入れます」と出す。通信できなければ、係が QR を読む。
  // 作り替えた端末は、押されたら必ず「入れます」と出し、記録を送らない。
  action press(r: str, faked: bool, online: bool): bool = {
    val mayIn = (if (plan == "noCount") true else hasLeft(r))
    val byStamp = not(faked) and mayIn and (if (plan == "offlineAccept") true else online)
    val byQr = not(faked) and not(online) and mayIn and plan != "offlineAccept" and plan != "offlineRefuse"
    val recorded = byQr or byStamp and online
    val enters = faked or byStamp or byQr or plan == "ignoreAnswer"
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
    people' = (if (plan == "showUnpressed") people + 1 else people), counter' = (if (plan == "showUnpressed") counter + 1 else counter), pressedIn' = pressedIn, qrIn' = qrIn, freeIn' = freeIn, wronglyTurnedAway' = wronglyTurnedAway,
  }
  // 係が通っても、人数計は一人と数える。
  action miscount = all {
    miscounted < SLACK, miscounted' = miscounted + 1, counter' = counter + 1, plan' = plan,
    used' = used, people' = people, pressedIn' = pressedIn, qrIn' = qrIn, freeIn' = freeIn, notPressed' = notPressed, wronglyTurnedAway' = wronglyTurnedAway,
  }
  // 二人が並んで通り、人数計が一人と数える。
  action undercount = all {
    miscounted > -SLACK, counter > 0, miscounted' = miscounted - 1, counter' = counter - 1, plan' = plan,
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

  // 変えた決まり。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "showUnpressed", "ignoreAnswer", "noCount", "offlineAccept", "offlineRefuse", "compareIssued", "stampOnly")
  action stepAsAgreed = all { plan == "asAgreed", step }             // 決まりを変えない。どの性質も通る
  action stepShowUnpressed = all { plan == "showUnpressed", step }   // 押していない人も、「入れます」と出ていれば入れる
  action stepIgnoreAnswer = all { plan == "ignoreAnswer", step }     // 押した後に「入れます」と出なくても、入れる
  action stepNoCount = all { plan == "noCount", step }               // 本部が残りを確かめない
  action stepOfflineAccept = all { plan == "offlineAccept", step }   // 端末が通信できなくても、「入れます」と出た人を入れる。記録は送れない
  action stepOfflineRefuse = all { plan == "offlineRefuse", step }   // 端末が通信できない人を、QR を読まずに断る
  action stepCompareIssued = all { plan == "compareIssued", step }   // 人数計を使わず、記録が、発行した回数の合計の3回を超えたら疑う
  action stepStampOnly = all { plan == "stampOnly", step }           // 人数計を、スタンプの記録だけと比べる
}
