// 記録が届くことと、その日を締めることが重なっても、届いた記録がどれも一度だけ数えられるか。
// 数は、届いた記録の件数と、発行した回数から求める。どの入場が使い終えた分かは決めない。
// 決まり：入場の集計の業務知識の「入口の記録を受ける」「その日を締める」「使い終えた回数と、超えた件数」「遷移制約」と、永続化の「操作が重なったとき」。
//   usedWithinIssued       使い終えた回数が、発行した回数を超えない
//   oneRowEach             同じ入口の同じ番号の記録は、一件だけである
//   nothingLost            受け取ったと返した記録は、すべて残っている
//   allCounted             使い終えた回数と超えた件数を足すと、残っている記録の件数になる
//   closesCompleteOrLate   締めた時には、記録がそろっていたか、期限を過ぎていた
//   incompleteTold         記録がそろわずに締めた日は、そろわなかった日だと残っている
//   answerNeverShrinks     締めた後に答えた数は、減らない
// どの処理も、判定に使う事実を読む一歩と、確定する一歩に分けた。同じ記録は、何度でも届く。重なる受け取りと締める処理は、二つずつまでである。
module arrival_and_closing {
  type Arrival = { entry: int, stored: bool }
  type Closing = { busy: bool, complete: bool }
  pure val ENTRIES: Set[int] = Set(1, 2, 3)
  pure val PAIR: Set[int] = Set(1, 2)
  pure val NO_ARRIVAL: Arrival = { entry: 0, stored: false }
  pure val NO_CLOSING: Closing = { busy: false, complete: false }

  var issued: int                    // 発行した回数
  var late: bool                     // 期限を過ぎた
  var rows: int -> int               // 記録ごとの、残っている行の数
  var received: Set[int]             // 端末に「受け取った」と返した記録
  var closed: bool                   // その日を締めた
  var complete: bool                 // そろって締めたと残した
  var atClose: { stored: Set[int], late: bool }   // 締めた時の本当の姿（検査のためだけに持つ）
  var answered: int                  // 締めた後に答えた、使い終えた回数と超えた件数の合計の、いちばん大きい値（検査のためだけに持つ）
  var arrivals: int -> Arrival       // 読み終えて、まだ確定していない、記録の受け取り
  var closings: int -> Closing       // 読み終えて、まだ確定していない、締める処理

  def stored: Set[int] = ENTRIES.filter(e => rows.get(e) > 0)
  def count: int = ENTRIES.fold(0, (n, e) => n + rows.get(e))
  // 使い終えた回数と、超えた件数。値としては残さず、記録から求める。
  def used: int = if (count < issued) count else issued
  def excess: int = count - used

  action init = { nondet n = Set(1, 2).oneOf() initWith(n) }
  action initWith(n: int): bool = all {
    issued' = n, late' = false, rows' = ENTRIES.mapBy(e => 0), received' = Set(), closed' = false, complete' = false, atClose' = { stored: Set(), late: false }, answered' = 0,
    arrivals' = PAIR.mapBy(p_ => NO_ARRIVAL), closings' = PAIR.mapBy(p_ => NO_CLOSING),
  }
  action keepDay = all { issued' = issued, late' = late, closed' = closed, complete' = complete, atClose' = atClose }

  // 受け取りの、読む一歩。
  action readArrival(p: int, e: int): bool = all {
    arrivals.get(p) == NO_ARRIVAL, arrivals' = arrivals.set(p, { entry: e, stored: rows.get(e) > 0 }),
    rows' = rows, received' = received, closings' = closings, keepDay, answered' = answered,
  }
  // 受け取りの、確定する一歩。同じ番号の有無を、確定の時点で確かめる。残りが無くても、締めた後でも足す。
  action commitArrival(p: int): bool = {
    val e = arrivals.get(p).entry
    val known = rows.get(e) > 0
    all {
      arrivals.get(p) != NO_ARRIVAL, arrivals' = arrivals.set(p, NO_ARRIVAL), closings' = closings, keepDay, answered' = answered,
      rows' = if (known) rows else rows.setBy(e, n => n + 1), received' = received.union(Set(e)),
    }
  }
  // 締める処理の、読む一歩と、確定する一歩。期限の前で記録がそろっていなければ、締めない。もう締めていれば、何も変えない。
  action readClosing(p: int): bool = all {
    not(closed), not(closings.get(p).busy), closings' = closings.set(p, { busy: true, complete: stored == ENTRIES }),
    rows' = rows, received' = received, arrivals' = arrivals, keepDay, answered' = answered,
  }
  action commitClosing(p: int): bool = all {
    closings.get(p).busy, closings' = closings.set(p, NO_CLOSING), rows' = rows, received' = received, arrivals' = arrivals, answered' = answered,
    if (closed or (stored != ENTRIES and not(late))) keepDay
    else all {
      closed' = true, complete' = stored == ENTRIES,
      atClose' = { stored: stored, late: late }, issued' = issued, late' = late,
    },
  }
  // 締めた後に、数を尋ねられて答える。
  action answer = all {
    closed, answered < used + excess, answered' = used + excess, rows' = rows, received' = received, arrivals' = arrivals, closings' = closings, keepDay,
  }
  action passDeadline = all {
    not(late), late' = true, issued' = issued, closed' = closed, complete' = complete, atClose' = atClose,
    rows' = rows, received' = received, arrivals' = arrivals, closings' = closings, answered' = answered,
  }
  action step = {
    nondet p = PAIR.oneOf()
    nondet e = ENTRIES.oneOf()
    any { readArrival(p, e), commitArrival(p), readClosing(p), commitClosing(p), answer, passDeadline }
  }

  val usedWithinIssued = used <= issued
  val oneRowEach = ENTRIES.forall(e => rows.get(e) <= 1)
  val nothingLost = received.subseteq(stored)
  val allCounted = used + excess == count
  val closesCompleteOrLate = closed implies atClose.stored == ENTRIES or atClose.late
  val incompleteTold = closed implies complete == (atClose.stored == ENTRIES)
  val answerNeverShrinks = answered <= used + excess

  // 重なりが起きる例
  action arrive(p: int, e: int): bool = readArrival(p, e).then(commitArrival(p))
  // 重なりの無い一日。三件が時刻と違う順に届き、そろって締める。
  run ordinaryDayTest =
    initWith(2).then(arrive(1, 3)).then(arrive(1, 1)).then(arrive(1, 2)).then(readClosing(1)).then(commitClosing(1)).expect(closed and complete and used == 2 and excess == 1)
  // 締める処理が読んだ後に、最後の一件が届く。
  run arrivedWhileClosingTest =
    initWith(1).then(arrive(1, 3)).then(arrive(1, 2)).then(readClosing(1)).then(arrive(1, 1)).then(commitClosing(1)).expect(closed and complete and used == 1 and excess == 2)
  // 同じ記録の二つの受け取りが、どちらも「まだ無い」と読む。
  run sameRecordTwiceTest =
    initWith(1).then(readArrival(1, 1)).then(readArrival(2, 1)).then(commitArrival(1)).then(commitArrival(2)).expect(count == 1)
  // BDD-ADMISSION-COUNT-016：締める前だと読んだ受け取りが、期限に締めた後で確定する。記録は残り、数に入る。
  run closedWhileArrivingTest =
    initWith(1).then(arrive(1, 2)).then(passDeadline).then(readArrival(1, 1)).then(readClosing(1)).then(commitClosing(1)).then(answer).then(commitArrival(1))
      .expect(closed and not(complete) and used == 1 and excess == 1)
  // 締めた後に二件が続けて見つかっても、使い終えた回数は、発行した回数で止まる。
  run twoLateRecordsTest =
    initWith(2).then(arrive(1, 1)).then(passDeadline).then(readClosing(1)).then(commitClosing(1)).then(readArrival(1, 2)).then(readArrival(2, 3)).then(commitArrival(1)).then(commitArrival(2))
      .expect(used == 2 and excess == 1)
  // BDD-ADMISSION-COUNT-004：期限の前に、一件が足りないまま締めようとする。締まらない。
  run closeBeforeCompleteTest =
    initWith(1).then(arrive(1, 1)).then(arrive(1, 2)).then(readClosing(1)).then(commitClosing(1)).expect(not(closed) and count == 2)
  // 二人が続けて締めても、先に残したことは変わらない。
  run closedTwiceTest =
    initWith(1).then(passDeadline).then(arrive(1, 2)).then(readClosing(1)).then(readClosing(2)).then(commitClosing(1)).then(arrive(1, 1)).then(commitClosing(2)).expect(not(complete) and count == 2)
}
