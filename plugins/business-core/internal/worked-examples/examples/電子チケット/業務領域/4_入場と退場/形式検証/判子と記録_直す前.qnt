// 来場者の端末が判定するスタンプで、係が押した人だけが入り、払わずに入る人が増えたことに、全体の数で気づけるか（直す前）。
// 権利と人数は「判子と記録.qnt」と同じである。使い方だけが違う五つの案を並べる。人数計の数え違いは、無いものとした。
//
//   quint run "判子と記録_直す前.qnt" --step=stepScreenOnly --invariant=pressedOnly
//     → 違反。押さずに画面だけを見て通すと、判子の無い所で「入れます」と出した人が入る。
//   quint run "判子と記録_直す前.qnt" --step=stepCompareIssued --invariant=freeEntryShows
//     → 違反。発行した回数より記録が多いかだけを見ても、払わずに入った人は出てこない。
//   quint run "判子と記録_直す前.qnt" --step=stepCompareIssued --invariant=recordsWithinRights
//     → 違反なし。作り替えた端末は記録を残さないので、払わずに何人入っても、発行した回数と記録は食い違わない。
//   quint run "判子と記録_直す前.qnt" --step=stepNoSignal --invariant=eachFakeMovesTheGap
//     → 違反。電波の無い所で使うと、正しく入った人の記録も残らず、差が払わずに入った人を表さない。
//   quint run "判子と記録_直す前.qnt" --step=stepNoSignalRefuse --invariant=neverTurnedAwayWithUsesLeft
//     → 違反。電波の無い所で、記録を送れない人を断ると、残りのある人が入れない。
//   quint run "判子と記録_直す前.qnt" --step=stepNoCount --invariant=recordsWithinRights
//     → 違反。本部が残りを確かめずに記録すると、権利の回数を超えた記録が残る。
module stamp_before {
  pure val RIGHTS: Set[str] = Set("none", "once", "twice")
  pure val LISTED: str -> int = Map("none" -> 0, "once" -> 1, "twice" -> 2)
  pure val MOST: int = 4

  var used: str -> int      // 本部に残った、スタンプの入場の記録
  var counter: int          // 人数計が示す人数
  var people: int           // 本当に入った人数
  var pressedIn: int        // そのうち、係が押した人数
  var freeIn: int           // そのうち、作り替えた端末で、記録を残さずに入った人数
  var notPressed: int       // 押されずに送られた記録の数
  var wronglyTurnedAway: bool

  def records: int = RIGHTS.fold(0, (sum, r) => sum + used.get(r))
  def hasLeft(r: str): bool = used.get(r) < LISTED.get(r)

  action init = all {
    used' = RIGHTS.mapBy(_ => 0), counter' = 0, people' = 0, pressedIn' = 0, freeIn' = 0, notPressed' = 0, wronglyTurnedAway' = false,
  }
  action record(r: str, enters: bool, pressed: bool, counted: bool, recorded: bool, faked: bool): bool = all {
    people < MOST,
    used' = if (recorded) used.setBy(r, n => n + 1) else used,
    people' = if (enters) people + 1 else people, pressedIn' = if (enters and pressed) pressedIn + 1 else pressedIn,
    counter' = if (enters and counted) counter + 1 else counter, freeIn' = if (enters and faked) freeIn + 1 else freeIn,
    notPressed' = notPressed, wronglyTurnedAway' = (wronglyTurnedAway or (not(enters) and hasLeft(r))),
  }

  action step = stepScreenOnly
  // 案1：係は押さず、「入れます」と出た画面を見て通す。
  action stepScreenOnly = { nondet r = RIGHTS.oneOf() record(r, true, false, true, false, true) }
  // 案2：人数計を置かず、発行した回数と記録の数だけを比べる。
  action stepCompareIssued = {
    nondet r = RIGHTS.oneOf()
    nondet faked = Set(true, false).oneOf()
    val ok = not(faked) and hasLeft(r)
    record(r, faked or ok, true, false, ok, faked)
  }
  // 案3：電波の無い所で押し、「入れます」と出た人を入れる。正しい端末も、記録を送れない。
  action stepNoSignal = {
    nondet r = RIGHTS.oneOf()
    nondet faked = Set(true, false).oneOf()
    record(r, faked or hasLeft(r), true, true, false, faked)
  }
  // 案4：電波の無い所で押し、記録を送れない人を断る。
  action stepNoSignalRefuse = { nondet r = RIGHTS.oneOf() record(r, false, true, true, false, false) }

  // 案5：本部が、残りを確かめずに記録し、「入れます」と答える。
  action stepNoCount = { nondet r = RIGHTS.oneOf() record(r, true, true, true, true, false) }

  val pressedOnly = people == pressedIn
  val eachFakeMovesTheGap = counter - records == freeIn - notPressed
  val recordsWithinRights = RIGHTS.forall(r => used.get(r) <= LISTED.get(r))
  // 記録が、発行した回数の合計の3回を超えたら疑う。
  val freeEntryShows = freeIn > 0 implies records > 3
  val neverTurnedAwayWithUsesLeft = not(wronglyTurnedAway)
}
