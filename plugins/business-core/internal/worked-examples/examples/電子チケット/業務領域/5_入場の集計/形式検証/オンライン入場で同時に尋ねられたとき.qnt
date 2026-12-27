// オンライン入場のエリアで、同じ権利や同じ一押しの残りが同時に尋ねられても、残りの回数まで一人ずつ入れるか（直した後）。
// 確かめる決まりと、性質の名前：
//   入場の集計の業務知識 状態不変条件1「使い終えた回数は、発行した回数以下である」             usedWithinIssued
//   入場の集計の永続化「届く順に依らず、発行した回数までだけが使い終えたになる」の、確定の時点でも成り立つこと
//     「何回目かが、発行した回数以下」                                                         usedWithinIssued
//     「入れる人の最後の入場の後に、そのエリアか外側の退場がある」                             neverInsideTwice
//   入場の集計の業務知識「残りを答えて入れる」
//     「オンライン入場の、外側のエリアに入っていない」なら拒む                                 insideOuterToo
//     「同じ一押しは、記録を足さず、前と同じに答える」                                         oneRecordPerPress、sameAnswerForSamePress
//     「残りが無く、まだ中にもいる時は、残りが無いと答える」                                   insideReasonHasRoom
//   入場の集計の永続化 「同じ残り1回を同時に尋ねられたら、先に確定した入場だけが成立する」  usedWithinIssued、neverInsideTwice
//   入場の集計の永続化 「同じ判子の押下について二度尋ねられても、使うのは1回だけ」          oneRecordPerPress、sameAnswerForSamePress
//
// 尋ねは、判定に使う事実を読む一歩と、記録を足して答える一歩に分けた。間に、別の尋ねと、出入りが先に確定できる。
// 「直す前」との違いは、読んだ値ではなく、確定の時点の値で判定することだけである。
//
// 捨てたもの：答えに添える残りの回数、何回目かの番号（数だけを数える）、時刻、退場の知らせの遅れ、紙と画面と判子の区別。
// 持ち主は一人で、同じエリアの権利を二つ持つ。Aは1回か2回、Bは1回である。一押しは3つ、同時の尋ねは2つまでである。
// 外側のエリアが無い場合と、オンライン入場の外側のエリアがある場合の両方を試す。
//
//   quint verify "オンライン入場で同時に尋ねられたとき.qnt" --backend=tlc --invariants usedWithinIssued oneRecordPerPress neverInsideTwice insideOuterToo sameAnswerForSamePress insideReasonHasRoom → 違反なし
//   quint test "オンライン入場で同時に尋ねられたとき.qnt" → 重なりが起きる例
module online_asks {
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
  // 尋ねの、確定する一歩。もう入れた一押しなら、記録を足さず、前と同じに「入れます」と答える。
  // そうでなければ、残りがあり、中におらず、外側に入っていることを、確定の時点で確かめる。
  // 断る理由は、確定の時点の値で、残り、中にいるか、外側の順に確かめ、初めに当たった一つである。
  def reasonOf(p: int): str = if (usedOf(RIGHT_OF.get(p)) >= issued.get(RIGHT_OF.get(p))) "noRoom" else if (insideTimes > 0) "inside" else if (hasOuter and not(outer)) "outer" else "none"
  action answer(q: int): bool = {
    val p = asks.get(q).press
    val again = records.get(p) > 0
    val allowed = and {
      not(again), usedOf(RIGHT_OF.get(p)) < issued.get(RIGHT_OF.get(p)), insideTimes == 0, hasOuter implies outer,
    }
    all {
      asks.get(q) != NO_ASK, asks' = asks.set(q, NO_ASK), keepWorld, outer' = outer,
      refusedAfterEntry' = (refusedAfterEntry or (not(again) and not(allowed) and records.get(p) > 0)),
      misled' = (misled or (not(again) and reasonOf(p) == "inside" and usedOf(RIGHT_OF.get(p)) >= issued.get(RIGHT_OF.get(p)))),
      records' = if (allowed) records.setBy(p, n => n + 1) else records,
      insideTimes' = if (allowed) insideTimes + 1 else insideTimes,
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

  action step = {
    nondet q = PAIR.oneOf()
    nondet p = PRESSES.oneOf()
    any { readAsk(q, p), answer(q), enterOuter, leaveOuter, leave, stutter }
  }

  val usedWithinIssued = RIGHTS.forall(r => usedOf(r) <= issued.get(r))
  val oneRecordPerPress = PRESSES.forall(p => records.get(p) <= 1)
  val neverInsideTwice = insideTimes <= 1
  val insideOuterToo = hasOuter and insideTimes > 0 implies outer
  val sameAnswerForSamePress = not(refusedAfterEntry)
  val insideReasonHasRoom = not(misled)

  // 重なりが起きる例
  // 残り1回の同じ権利が、二つの入口から同時に尋ねられる。
  run sameRightTogetherTest =
    initWith(1, false).then(readAsk(1, 1)).then(readAsk(2, 2)).then(answer(1)).expect(reasonOf(2) == "noRoom").then(answer(2))
      .expect(records.get(1) == 1 and records.get(2) == 0 and insideTimes == 1)
  // 同じ重なりで、間に退場しても、残りが無いので二人目は入れない。
  run sameRightAfterLeaveTest =
    initWith(1, false).then(readAsk(1, 1)).then(readAsk(2, 2)).then(answer(1)).then(leave).then(answer(2))
      .expect(records.get(2) == 0 and insideTimes == 0)
  // 同じ人の別の権利が、同時に尋ねられる。残りはどちらにもあるが、入れるのは一人ぶんである。
  run otherRightTogetherTest =
    initWith(1, false).then(readAsk(1, 1)).then(readAsk(2, 3)).then(answer(1)).expect(reasonOf(3) == "inside").then(answer(2))
      .expect(records.get(3) == 0 and insideTimes == 1)
  // 残り1回の権利で、同じ一押しについて、同時に二度尋ねられる。
  run samePressTogetherTest =
    initWith(1, false).then(readAsk(1, 1)).then(readAsk(2, 1)).then(answer(1)).then(answer(2))
      .expect(records.get(1) == 1 and usedOf("A") == 1 and insideTimes == 1 and not(refusedAfterEntry))
  // 外側にいると読んだ後に、外側を出る。
  run leftOuterMeanwhileTest =
    initWith(1, true).then(enterOuter).then(readAsk(1, 1)).then(leaveOuter).then(answer(1)).expect(insideTimes == 0)
  // 残りがあれば、退場した後の二度目は入れる。
  run secondVisitTest =
    initWith(2, false).then(readAsk(1, 1)).then(answer(1)).then(leave).then(readAsk(1, 2)).then(answer(1))
      .expect(usedOf("A") == 2 and insideTimes == 1)
}
