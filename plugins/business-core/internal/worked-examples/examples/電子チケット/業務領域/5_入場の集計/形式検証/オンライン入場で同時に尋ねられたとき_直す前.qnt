// オンライン入場で同時に尋ねられたとき.qnt で、確定する時に確かめる条件を、一つずつ外す。asAgreed は、今の決まりと同じに動く。
// 状態、数、性質の意味は、オンライン入場で同時に尋ねられたとき.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module online_asks_before {
  type Ask = { press: int, recorded: bool, room: bool, inside: bool, outerOk: bool }
  pure val RIGHTS: Set[str] = Set("A", "B")
  pure val PRESSES: Set[int] = Set(1, 2, 3)
  pure val RIGHT_OF: int -> str = Map(1 -> "A", 2 -> "A", 3 -> "B")    // 一押しごとに、使う権利
  pure val PAIR: Set[int] = Set(1, 2)                                 // 重なる二つの尋ね
  pure val NO_ASK: Ask = { press: 0, recorded: false, room: false, inside: false, outerOk: false }

  var issued: str -> int         // 発行した回数
  var hasOuter: bool             // オンライン入場の、外側のエリアがある
  var outer: bool                // 本人が、外側のエリアの中にいる
  var insideTimes: int           // 退場していない入場の数
  var records: int -> int        // 一押しごとの、使い終えたと数えた入場の記録の数
  var asks: int -> Ask           // 読み終えて、まだ答えていない尋ね
  var refusedAfterEntry: bool    // もう入れた一押しに「入れません」と答えた（検査のためだけに持つ）
  var misled: bool               // 残りが無いのに、理由を「まだ中にいる」と答えた（検査のためだけに持つ）

  def usedOf(r: str): int = PRESSES.filter(p => RIGHT_OF.get(p) == r).fold(0, (sum, p) => sum + records.get(p))

  action init = {
    nondet n = Set(1, 2).oneOf()
    nondet o = Set(true, false).oneOf()
    initWith(n, o)
  }
  action initWith(n: int, o: bool): bool = all {
    issued' = Map("A" -> n, "B" -> 1), hasOuter' = o, outer' = false, insideTimes' = 0,
    records' = PRESSES.mapBy(p => 0), asks' = PAIR.mapBy(q => NO_ASK), refusedAfterEntry' = false, misled' = false,
  }
  action keepWorld = all { issued' = issued, hasOuter' = hasOuter }

  // 尋ねの、読む一歩。同じ一押しについて、何度でも尋ねられる。
  action readAsk(q: int, p: int): bool = all {
    asks.get(q) == NO_ASK,
    asks' = asks.set(q, {
      press: p, recorded: records.get(p) > 0, room: usedOf(RIGHT_OF.get(p)) < issued.get(RIGHT_OF.get(p)),
      inside: insideTimes > 0, outerOk: hasOuter implies outer,
    }),
    keepWorld, outer' = outer, insideTimes' = insideTimes, records' = records, refusedAfterEntry' = refusedAfterEntry, misled' = misled,
  }
  // freshX が真なら確定の時点の値、偽なら読んだ値で判定する。knowsPress が偽なら、同じ一押しを見分けない。
  action answer(q: int, freshRoom: bool, freshInside: bool, freshOuter: bool, freshPress: bool, knowsPress: bool, insideFirst: bool): bool = {
    val ask = asks.get(q)
    val p = ask.press
    val again = knowsPress and (if (freshPress) records.get(p) > 0 else ask.recorded)
    val room = if (freshRoom) usedOf(RIGHT_OF.get(p)) < issued.get(RIGHT_OF.get(p)) else ask.room
    val placeOk = (if (freshInside) insideTimes == 0 else not(ask.inside)) and (if (freshOuter) hasOuter implies outer else ask.outerOk)
    val allowed = not(again) and room and placeOk
    all {
      ask != NO_ASK, asks' = asks.set(q, NO_ASK), keepWorld, outer' = outer,
      records' = if (allowed) records.setBy(p, n => n + 1) else records,
      insideTimes' = if (allowed) insideTimes + 1 else insideTimes,
      refusedAfterEntry' = (refusedAfterEntry or (not(again) and not(allowed) and records.get(p) > 0)),
      // insideFirst が真なら、残りより先に、中にいるかを理由にする。
      misled' = (misled or (insideFirst and not(again) and not(allowed) and insideTimes > 0 and usedOf(RIGHT_OF.get(p)) >= issued.get(RIGHT_OF.get(p)))),
    }
  }

  action moveTo(o: bool, i: int): bool = all {
    outer' = o, insideTimes' = i, keepWorld, records' = records, asks' = asks, refusedAfterEntry' = refusedAfterEntry, misled' = misled,
  }
  action enterOuter = all { hasOuter, not(outer), moveTo(true, insideTimes) }
  // 外側を出れば、内側も出たことになる。
  action leaveOuter = all { hasOuter, outer, moveTo(false, 0) }
  action leave = all { insideTimes > 0, moveTo(outer, 0) }
  action stutter = moveTo(outer, insideTimes)

  action others = {
    nondet q = PAIR.oneOf()
    nondet p = PRESSES.oneOf()
    any { readAsk(q, p), enterOuter, leaveOuter, leave, stutter }
  }
  // …Now が偽なら、読んだ時のままにする。
  action plan(roomNow: bool, insideNow: bool, outerNow: bool, pressNow: bool, knowsPress: bool, insideFirst: bool): bool = {
    nondet q = PAIR.oneOf()
    any { others, answer(q, roomNow, insideNow, outerNow, pressNow, knowsPress, insideFirst) }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan(true, true, true, true, true, false)             // 決まりを変えない。どの性質も通る
  action stepRoomAsRead = plan(false, true, true, true, true, false)          // 残りを、確かめ直さない
  action stepInsideAsRead = plan(true, false, true, true, true, false)        // 中にいるかを、確かめ直さない
  action stepOuterAsRead = plan(true, true, false, true, true, false)         // 外側にいるかを、確かめ直さない
  action stepPressAsRead = plan(true, true, true, false, true, false)         // 同じ一押しの記録があるかを、確かめ直さない
  action stepPressIgnored = plan(true, true, true, true, false, false)        // 同じ一押しを、見分けない
  action stepInsideFirst = plan(true, true, true, true, true, true)     // 断る理由を、残りより先に、中にいるかで選ぶ

  val usedWithinIssued = RIGHTS.forall(r => usedOf(r) <= issued.get(r))
  val oneRecordPerPress = PRESSES.forall(p => records.get(p) <= 1)
  val neverInsideTwice = insideTimes <= 1
  val insideOuterToo = hasOuter and insideTimes > 0 implies outer
  val sameAnswerForSamePress = not(refusedAfterEntry)
  val insideReasonHasRoom = not(misled)
}
