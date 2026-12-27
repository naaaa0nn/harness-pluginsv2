// スタンプで、係が押した人だけが入り、作り替えた端末のほかは、入った人の記録がどれも残るか。
// 決まり：入場と退場の業務知識の「判子」と「来場者が見せるもの」。
//   pressedOnly                  入った人は、係が押して「入れます」と出た人か、係が QR を読んで入れた人である
//   recordsWithinRights          記録の数が、権利の回数を超えない
//   onlyFakedLeavesNoRecord      入った人のうち記録が無いのは、作り替えた端末で入った人だけである
//   neverTurnedAwayWithUsesLeft  残りのある人を断らない
//   noFreeEntry は違反する。作り替えた端末で入ることは、防げないことを示す
module stamp {
  pure val RIGHTS: Set[str] = Set("none", "once", "twice")
  pure val LISTED: str -> int = Map("none" -> 0, "once" -> 1, "twice" -> 2)
  pure val MOST: int = 4

  var used: str -> int      // 本部に残った入場の記録。スタンプでも QR でも残る
  var people: int           // 本当に入った人数
  var pressedIn: int        // そのうち、係が押した後に「入れます」と出た人数
  var qrIn: int             // そのうち、係が QR を読んで入れた人数
  var freeIn: int           // そのうち、作り替えた端末で、記録を残さずに入った人数
  var notPressed: int       // 押されずに送られた記録の数
  var wronglyTurnedAway: bool

  def records: int = RIGHTS.fold(0, (sum, r) => sum + used.get(r))
  def hasLeft(r: str): bool = used.get(r) < LISTED.get(r)
  action init = all {
    used' = RIGHTS.mapBy(_ => 0), people' = 0, pressedIn' = 0, qrIn' = 0, freeIn' = 0, notPressed' = 0, wronglyTurnedAway' = false,
  }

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
      people < MOST,
      used' = if (recorded) used.setBy(r, n => n + 1) else used,
      people' = if (enters) people + 1 else people,
      pressedIn' = if (faked or byStamp) pressedIn + 1 else pressedIn, qrIn' = if (byQr) qrIn + 1 else qrIn, freeIn' = if (faked) freeIn + 1 else freeIn, notPressed' = notPressed,
      wronglyTurnedAway' = (wronglyTurnedAway or (not(enters) and hasLeft(r))),
    }
  }
  // 「入れます」と出していても、押していない人は入れない。送られた記録は残り、本人の残りが減る。
  action sendUnpressed(r: str): bool = all {
    hasLeft(r), used' = used.setBy(r, n => n + 1), notPressed' = notPressed + 1,
    people' = people, pressedIn' = pressedIn, qrIn' = qrIn, freeIn' = freeIn, wronglyTurnedAway' = wronglyTurnedAway,
  }
  action step = {
    nondet r = RIGHTS.oneOf()
    nondet faked = Set(true, false).oneOf()
    nondet online = Set(true, false).oneOf()
    any { press(r, faked, online), sendUnpressed(r) }
  }

  val pressedOnly = people == pressedIn + qrIn
  val recordsWithinRights = RIGHTS.forall(r => used.get(r) <= LISTED.get(r))
  val onlyFakedLeavesNoRecord = people == records - notPressed + freeIn
  val neverTurnedAwayWithUsesLeft = not(wronglyTurnedAway)
  val noFreeEntry = freeIn == 0

  // 場面に届いた例
  // 正しい端末は、残りの回数だけ入れる。
  run honestTest = init.then(press("once", false, true)).then(press("once", false, true)).expect(people == 1 and records == 1)
  // 端末が通信できなければ、QR で入れる。差は出ない。
  run offlineTest = init.then(press("once", false, false)).expect(people == 1 and qrIn == 1 and records == 1)
  // 権利の無い人も、作り替えた端末なら入れてしまう。記録は残らない。
  run fakedTest = init.then(press("once", false, true)).then(press("none", true, true)).expect(people == 2 and records == 1 and freeIn == 1)
  // 押されずに記録だけを送っても、入れない。
  run unpressedTest = init.then(sendUnpressed("once")).expect(people == 0 and records == 1)
}
