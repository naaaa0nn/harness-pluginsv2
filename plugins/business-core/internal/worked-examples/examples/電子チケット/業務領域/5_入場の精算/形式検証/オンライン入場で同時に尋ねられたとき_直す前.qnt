// オンライン入場のエリアで、同じ権利や同じ一押しの残りが同時に尋ねられても、残りの回数まで一人ずつ入れるか（直す前）。
// 状態、数、捨てたもの、性質と決まりの対応は「オンライン入場で同時に尋ねられたとき.qnt」と同じである。
// 確定の時点で確かめ直さないものだけが違う五つの案を並べる。案1から案4は、確かめ直すことを一つだけやめた形である。
//
//   quint run "オンライン入場で同時に尋ねられたとき_直す前.qnt" --step=stepRoomAsRead --invariant=usedWithinIssued
//     → 違反。どちらの尋ねも「残りが1回ある」と読み、間に退場すると、1回の権利を二度使い終える（状態不変条件1）。
//   quint run "オンライン入場で同時に尋ねられたとき_直す前.qnt" --step=stepInsideAsRead --invariant=neverInsideTwice
//     → 違反。どちらの尋ねも「中にいない」と読み、中にいる人をもう一度入れる。
//   quint run "オンライン入場で同時に尋ねられたとき_直す前.qnt" --step=stepOuterAsRead --invariant=insideOuterToo
//     → 違反。外側にいると読んだ後に外側を出た人を、内側に入れる。
//   quint run "オンライン入場で同時に尋ねられたとき_直す前.qnt" --step=stepPressAsRead --invariant=oneRecordPerPress
//     → 違反。同じ一押しの二つの尋ねが、どちらも「まだ記録が無い」と読み、間に退場すると、二回ぶんを使う。
//   quint run "オンライン入場で同時に尋ねられたとき_直す前.qnt" --step=stepPressAsRead --invariant=sameAnswerForSamePress
//     → 違反。「まだ記録が無い」と読んだまま答えると、もう入れた一押しに「まだ中にいる」と答える。
//   quint run "オンライン入場で同時に尋ねられたとき_直す前.qnt" --step=stepPressIgnored --invariant=sameAnswerForSamePress
//     → 違反。一押しを見分けないと、返事が届かずに尋ね直した人に、「まだ中にいる」と答える。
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

  def usedOf(r: str): int = PRESSES.filter(p => RIGHT_OF.get(p) == r).fold(0, (sum, p) => sum + records.get(p))

  action init = {
    nondet n = Set(1, 2).oneOf()
    nondet o = Set(true, false).oneOf()
    initWith(n, o)
  }
  action initWith(n: int, o: bool): bool = all {
    issued' = Map("A" -> n, "B" -> 1), hasOuter' = o, outer' = false, insideTimes' = 0,
    records' = PRESSES.mapBy(p => 0), asks' = PAIR.mapBy(q => NO_ASK), refusedAfterEntry' = false,
  }
  action keepWorld = all { issued' = issued, hasOuter' = hasOuter }

  // 尋ねの、読む一歩。同じ一押しについて、何度でも尋ねられる。
  action readAsk(q: int, p: int): bool = all {
    asks.get(q) == NO_ASK,
    asks' = asks.set(q, {
      press: p, recorded: records.get(p) > 0, room: usedOf(RIGHT_OF.get(p)) < issued.get(RIGHT_OF.get(p)),
      inside: insideTimes > 0, outerOk: hasOuter implies outer,
    }),
    keepWorld, outer' = outer, insideTimes' = insideTimes, records' = records, refusedAfterEntry' = refusedAfterEntry,
  }
  // freshX が真なら確定の時点の値、偽なら読んだ値で判定する。knowsPress が偽なら、同じ一押しを見分けない。
  action answer(q: int, freshRoom: bool, freshInside: bool, freshOuter: bool, freshPress: bool, knowsPress: bool): bool = {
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
    }
  }

  action moveTo(o: bool, i: int): bool = all {
    outer' = o, insideTimes' = i, keepWorld, records' = records, asks' = asks, refusedAfterEntry' = refusedAfterEntry,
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
  action step = stepRoomAsRead
  // 案1：残りだけを、読んだままにする。
  action stepRoomAsRead = { nondet q = PAIR.oneOf() any { others, answer(q, false, true, true, true, true) } }
  // 案2：中にいるかだけを、読んだままにする。
  action stepInsideAsRead = { nondet q = PAIR.oneOf() any { others, answer(q, true, false, true, true, true) } }
  // 案3：外側にいるかだけを、読んだままにする。
  action stepOuterAsRead = { nondet q = PAIR.oneOf() any { others, answer(q, true, true, false, true, true) } }
  // 案4：一押しの記録の有無だけを、読んだままにする。
  action stepPressAsRead = { nondet q = PAIR.oneOf() any { others, answer(q, true, true, true, false, true) } }
  // 案5：同じ一押しを見分けない。
  action stepPressIgnored = { nondet q = PAIR.oneOf() any { others, answer(q, true, true, true, true, false) } }

  val usedWithinIssued = RIGHTS.forall(r => usedOf(r) <= issued.get(r))
  val oneRecordPerPress = PRESSES.forall(p => records.get(p) <= 1)
  val neverInsideTwice = insideTimes <= 1
  val insideOuterToo = hasOuter and insideTimes > 0 implies outer
  val sameAnswerForSamePress = not(refusedAfterEntry)
}
