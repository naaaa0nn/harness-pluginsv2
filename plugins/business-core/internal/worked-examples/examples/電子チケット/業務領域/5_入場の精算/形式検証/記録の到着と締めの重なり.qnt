// 記録が届くことと、その日を締めることが重なっても、届いた記録がどれも一度だけ数えられるか（直した後）。
// 確かめる決まりと、性質の名前：
//   入場の精算の業務知識 状態不変条件1「使い終えた回数は、発行した回数以下である」       usedWithinIssued
//   入場の精算の業務知識 状態不変条件2「数え方の決まった入場は、どれも無くならない」     everyRecordCounted
//   入場の精算の業務知識 遷移制約「使い終えたと、数えないと決めたからは、移らない」     decidedStays
//   入場の精算の永続化 BDD-ADMISSION-SETTLEMENT-008「確定の時点の記録で数え直す」       everyRecordCounted、countedByTime
//   入場の精算の永続化 BDD-ADMISSION-SETTLEMENT-009「もう届いていると返す」             oneRowEach
//   入場の精算の永続化 BDD-ADMISSION-SETTLEMENT-016「受け取りの確定前にその日が締まったら、残りの有無で決める」  everyRecordCounted、leftOutOnlyWhenFull
//   入場の精算の永続化 BDD-ADMISSION-SETTLEMENT-017「締めた後の二件が同じ残り1回を使わない」  usedWithinIssued、leftOutOnlyWhenFull
//   入場の精算の業務知識 BDD-ADMISSION-SETTLEMENT-004、「その日を締める」の拒否条件           closesCompleteOrLate
//
// どの処理も、判定に使う事実を読む一歩と、確定する一歩に分けた。間に、ほかの処理が先に確定できる。
// 重なる受け取りは二つまで、重なる締める処理も二つまでである。同じ記録は、何度でも届く。
// 「直す前」には、確定の時点での確かめ直しか、決まりを、一つずつ外した案を並べる。
//
//   leftOutOnlyWhenFull    調べている、数えないと決めたになる記録があるのは、発行した回数をすべて使い終えた時だけである
//   closesCompleteOrLate   締めた時には、記録がそろっていたか、期限を過ぎていた
//
// 捨てたもの：来場者の名、認証手段、代金、不正の決定。権利は一つで、発行した回数は1回か2回、入場の記録は3件である。
// 記録は、時刻の早い順に1、2、3とした。届く順はすべて試すので、時刻と届く順の食い違いはすべて現れる。
//
//   quint verify "記録の到着と締めの重なり.qnt" --backend=tlc --invariants usedWithinIssued oneRowEach everyRecordCounted countedByTime decidedStays leftOutOnlyWhenFull closesCompleteOrLate → 違反なし
//   quint test "記録の到着と締めの重なり.qnt" → 重なりが起きる例
module arrival_and_closing {
  type Arrival = { entry: int, stored: bool, closed: bool, room: bool }
  type Closing = { busy: bool, seen: Set[int] }
  pure val ENTRIES: Set[int] = Set(1, 2, 3)     // 番号の小さいほうが、端末の記した時刻が早い
  pure val PAIR: Set[int] = Set(1, 2)           // 重なる二つの処理
  pure val NO_ARRIVAL: Arrival = { entry: 0, stored: false, closed: false, room: false }
  pure val NO_CLOSING: Closing = { busy: false, seen: Set() }
  // 時刻の早い順に n 件。
  pure def earliest(s: Set[int], n: int): Set[int] = s.filter(e => s.filter(x => x < e).size() < n)

  var issued: int                    // 発行した回数
  var late: bool                     // 最終日の三日後の17時を過ぎた
  var rows: int -> int               // 記録ごとの、残っている行の数
  var closed: bool                   // その日を締めた
  var atClose: Set[int]              // 締めた時に残っていた記録（検査のためだけに持つ）
  var lateAtClose: bool              // 締めた時に、期限を過ぎていた（検査のためだけに持つ）
  var used: Set[int]
  var checking: Set[int]
  var notCounted: Set[int]
  var everUsed: Set[int]             // 一度でも使い終えたになった記録（検査のためだけに持つ）
  var everNotCounted: Set[int]       // 一度でも数えないと決めた記録（検査のためだけに持つ）
  var arrivals: int -> Arrival       // 読み終えて、まだ確定していない、記録の受け取り
  var closings: int -> Closing       // 読み終えて、まだ確定していない、締める処理

  val stored = ENTRIES.filter(e => rows.get(e) > 0)

  action init = { nondet n = Set(1, 2).oneOf() initWith(n) }
  action initWith(n: int): bool = all {
    issued' = n, late' = false, rows' = ENTRIES.mapBy(e => 0), closed' = false, atClose' = Set(), lateAtClose' = false,
    used' = Set(), checking' = Set(), notCounted' = Set(), everUsed' = Set(), everNotCounted' = Set(),
    arrivals' = PAIR.mapBy(p => NO_ARRIVAL), closings' = PAIR.mapBy(p => NO_CLOSING),
  }
  action keepDay = all { issued' = issued, late' = late, closed' = closed, atClose' = atClose, lateAtClose' = lateAtClose }
  action count(u: Set[int], c: Set[int], n: Set[int]): bool = all {
    used' = u, checking' = c, notCounted' = n, everUsed' = everUsed.union(u), everNotCounted' = everNotCounted.union(n),
  }
  action keepCount = count(used, checking, notCounted)

  // 受け取りの、読む一歩。同じ記録は何度でも届く。
  action readArrival(p: int, e: int): bool = all {
    arrivals.get(p) == NO_ARRIVAL,
    arrivals' = arrivals.set(p, { entry: e, stored: rows.get(e) > 0, closed: closed, room: used.size() < issued }),
    rows' = rows, closings' = closings, keepDay, keepCount,
  }
  // 受け取りの、確定する一歩。同じ番号の有無、締めたかどうか、残りを、確定の時点で判定する。
  action commitArrival(p: int): bool = {
    val e = arrivals.get(p).entry
    all {
      arrivals.get(p) != NO_ARRIVAL, arrivals' = arrivals.set(p, NO_ARRIVAL), closings' = closings, keepDay,
      // もう届いている。
      if (stored.contains(e)) all { rows' = rows, keepCount }
      else all {
        rows' = rows.set(e, 1),
        if (not(closed)) keepCount
        // 締めた後に見つかった記録は、残りがあれば使い終え、無ければ主催者の負担として数えない。
        else if (used.size() < issued) count(used.union(Set(e)), checking, notCounted)
        else count(used, checking, notCounted.union(Set(e))),
      },
    }
  }

  // 締める処理の、読む一歩。
  action readClosing(p: int): bool = all {
    not(closed), not(closings.get(p).busy),
    closings' = closings.set(p, { busy: true, seen: stored }),
    rows' = rows, arrivals' = arrivals, keepDay, keepCount,
  }
  // 締める処理の、確定する一歩。確定の時点の記録で数え直す。もう締めていれば、何も変えない。
  // 期限の前で記録がそろっていなければ、締めない。
  action commitClosing(p: int): bool = all {
    closings.get(p).busy, closings' = closings.set(p, NO_CLOSING), rows' = rows, arrivals' = arrivals,
    if (closed or (stored != ENTRIES and not(late))) all { keepDay, keepCount }
    else all {
      closed' = true, atClose' = stored, lateAtClose' = late, issued' = issued, late' = late,
      count(earliest(stored, issued), stored.exclude(earliest(stored, issued)), notCounted),
    },
  }

  action passDeadline = all {
    not(late), late' = true, issued' = issued, closed' = closed, atClose' = atClose, lateAtClose' = lateAtClose,
    rows' = rows, arrivals' = arrivals, closings' = closings, keepCount,
  }
  action stutter = all { keepDay, keepCount, rows' = rows, arrivals' = arrivals, closings' = closings }

  action step = {
    nondet p = PAIR.oneOf()
    nondet e = ENTRIES.oneOf()
    any { readArrival(p, e), commitArrival(p), readClosing(p), commitClosing(p), passDeadline, stutter }
  }

  val usedWithinIssued = used.size() <= issued
  val oneRowEach = ENTRIES.forall(e => rows.get(e) <= 1)
  val everyRecordCounted = and {
    used.intersect(checking) == Set(), used.intersect(notCounted) == Set(), checking.intersect(notCounted) == Set(),
    closed implies used.union(checking).union(notCounted) == stored,
  }
  // 右の答えは、届いた順をどこにも使わない。
  val countedByTime = closed implies used.intersect(atClose) == earliest(atClose, issued)
  val leftOutOnlyWhenFull = checking.union(notCounted) != Set() implies used.size() == issued
  val closesCompleteOrLate = closed implies atClose == ENTRIES or lateAtClose
  val decidedStays = everUsed.subseteq(used) and everNotCounted.subseteq(notCounted)

  // 重なりが起きる例
  action arrive(p: int, e: int): bool = readArrival(p, e).then(commitArrival(p))
  // 重なりの無い一日。三件が時刻と違う順に届き、そろって締める。
  run ordinaryDayTest =
    initWith(2).then(arrive(1, 3)).then(arrive(1, 1)).then(arrive(1, 2)).then(readClosing(1)).then(commitClosing(1))
      .expect(closed and not(late) and used == Set(1, 2) and checking == Set(3))
  // BDD-ADMISSION-SETTLEMENT-008：締める処理が2だけだと読んだ後に、時刻の早い1が届く。
  run arrivedWhileClosingTest =
    initWith(1).then(arrive(1, 3)).then(arrive(1, 2)).then(readClosing(1)).then(arrive(1, 1)).then(commitClosing(1))
      .expect(closed and used == Set(1) and checking == Set(2, 3))
  // BDD-ADMISSION-SETTLEMENT-009：同じ記録の二つの受け取りが、どちらも「まだ無い」と読む。
  run sameRecordTwiceTest =
    initWith(1).then(readArrival(1, 1)).then(readArrival(2, 1)).then(commitArrival(1)).then(commitArrival(2))
      .expect(rows.get(1) == 1 and arrivals.get(2) == NO_ARRIVAL)
  // BDD-ADMISSION-SETTLEMENT-016：締める前だと読んだ受け取りが、期限に締めた後で確定する。残りが無いので、数えないと決める。
  run closedWhileArrivingTest =
    initWith(1).then(arrive(1, 2)).then(passDeadline).then(readArrival(1, 1)).then(readClosing(1)).then(commitClosing(1)).then(commitArrival(1))
      .expect(used == Set(2) and notCounted == Set(1))
  // BDD-ADMISSION-SETTLEMENT-016：同じ重なりで、残りがあれば、使い終えたになる。
  run closedWhileArrivingWithRoomTest =
    initWith(2).then(arrive(1, 2)).then(passDeadline).then(readArrival(1, 1)).then(readClosing(1)).then(commitClosing(1)).then(commitArrival(1))
      .expect(used == Set(1, 2) and notCounted == Set())
  // BDD-ADMISSION-SETTLEMENT-017：2回のうち1回を使い終えて締めた後に見つかった二件が、どちらも「残りが1回ある」と読む。
  run twoLateRecordsTest =
    initWith(2).then(arrive(1, 1)).then(passDeadline).then(readClosing(1)).then(commitClosing(1)).then(readArrival(1, 2)).then(readArrival(2, 3))
      .then(commitArrival(1)).then(commitArrival(2)).expect(used == Set(1, 2) and notCounted == Set(3))
  // BDD-ADMISSION-SETTLEMENT-004：期限の前に、一件が足りないまま締めようとする。締まらず、届いた記録はまだ決めていないままである。
  run closeBeforeCompleteTest =
    initWith(1).then(arrive(1, 1)).then(arrive(1, 2)).then(readClosing(1)).then(commitClosing(1))
      .expect(not(closed) and used == Set() and checking == Set() and stored == Set(1, 2))
  // 二人が続けて締めても、先に決まった数え方は変わらない。
  run closedTwiceTest =
    initWith(1).then(passDeadline).then(arrive(1, 2)).then(readClosing(1)).then(readClosing(2)).then(commitClosing(1)).then(arrive(1, 1))
      .then(commitClosing(2)).expect(used == Set(2) and notCounted == Set(1))
}
