// 記録が届くことと、その日を締めることが重なっても、届いた記録がどれも一度だけ数えられるか（直した後）。
// 確かめる決まりと、性質の名前：
//   入場の集計の業務知識 状態不変条件1「使い終えた回数は、発行した回数以下である」       usedWithinIssued
//   入場の集計の業務知識 状態不変条件2「分類が決まった入場はすべて記録に残る」     everyRecordCounted
//   入場の集計の業務知識 「締める時の数え方」（別の人だったと決めた入場）                otherNeverUsed
//   入場の集計の業務知識 遷移制約「別の人だったと分かったときのほかは、移らない」     decidedStays
//   入場の集計の永続化 BDD-ADMISSION-COUNT-008「確定の時点の記録で数え直す」       everyRecordCounted、countedByTime
//   入場の集計の永続化 BDD-ADMISSION-COUNT-009「もう届いていると返す」             oneRowEach
//   入場の集計の永続化 BDD-ADMISSION-COUNT-016「受け取りの確定前にその日が締まったら、残りの有無で決める」  everyRecordCounted、leftOutOnlyWhenFull
//   入場の集計の永続化 BDD-ADMISSION-COUNT-017「締めた後の二件が同じ残り1回を使わない」  usedWithinIssued、leftOutOnlyWhenFull
//   入場の集計の業務知識 BDD-ADMISSION-COUNT-004、「その日を締める」の拒否条件           closesCompleteOrLate
//
// どの処理も、判定に使う事実を読む一歩と、確定する一歩に分けた。間に、ほかの処理が先に確定できる。
// 重なる受け取りは二つまで、重なる締める処理も二つまでである。同じ記録は、何度でも届く。
// 「直す前」には、確定の時点での確かめ直しか、決まりを、一つずつ外した案を並べる。
//
//   leftOutOnlyWhenFull    超えたになる記録があるのは、発行した回数をすべて使い終えた時だけである
//   closesCompleteOrLate   締めた時には、記録がそろっていたか、期限を過ぎていた
//
// 捨てたもの：来場者の名、認証手段。別の人だったという決定は、決めた後に入れた入場の記録と一緒に届く。権利は一つで、発行した回数は1回か2回、入場の記録は3件である。
// 記録は、時刻の早い順に1、2、3とした。届く順はすべて試すので、時刻と届く順の食い違いはすべて現れる。
//
//   quint verify "記録の到着と締めの重なり.qnt" --backend=tlc --invariants usedWithinIssued oneRowEach everyRecordCounted countedByTime otherNeverUsed decidedStays leftOutOnlyWhenFull closesCompleteOrLate → 違反なし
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
  var says: int -> int               // その入場を入れる時に、窓口係が「別の人だった」と決めた、先の入場の番号。無ければ0
  var late: bool
  var rows: int -> int               // 記録ごとの、残っている行の数
  var closed: bool                   // その日を締めた
  var atClose: Set[int]              // 締めた時に残っていた記録（検査のためだけに持つ）
  var lateAtClose: bool              // 締めた時に、期限を過ぎていた（検査のためだけに持つ）
  var used: Set[int]
  var excess: Set[int]               // 超えた
  var other: Set[int]                // 別の人が入った
  var everUsed: Set[int]             // 一度でも使い終えたになった記録（検査のためだけに持つ）
  var everExcess: Set[int]           // 一度でも超えたになった記録（検査のためだけに持つ）
  var arrivals: int -> Arrival       // 読み終えて、まだ確定していない、記録の受け取り
  var closings: int -> Closing       // 読み終えて、まだ確定していない、締める処理

  val stored = ENTRIES.filter(e => rows.get(e) > 0)
  val arrivedLater = if (closed) stored.exclude(atClose) else Set()
  // 届いている記録の中で、別の人だったと決めてある入場。
  def toldOther(s: Set[int]): Set[int] = s.filter(f => s.exists(e => says.get(e) == f))

  // 一つの入場を、別の人だったと決めるのは一度だけである。決めるのは、後から入れる時なので、番号の大きいほうが小さいほうを指す。
  pure val DECISIONS: Set[int -> int] = Set(Map(1 -> 0, 2 -> 0, 3 -> 0), Map(1 -> 0, 2 -> 1, 3 -> 0), Map(1 -> 0, 2 -> 0, 3 -> 1), Map(1 -> 0, 2 -> 0, 3 -> 2), Map(1 -> 0, 2 -> 1, 3 -> 2))
  action init = { nondet n = Set(1, 2).oneOf() nondet d = DECISIONS.oneOf() initWith(n, d) }
  action initWith(n: int, d: int -> int): bool = all {
    issued' = n, says' = d, late' = false, rows' = ENTRIES.mapBy(e => 0), closed' = false, atClose' = Set(), lateAtClose' = false,
    used' = Set(), excess' = Set(), other' = Set(), everUsed' = Set(), everExcess' = Set(),
    arrivals' = PAIR.mapBy(p => NO_ARRIVAL), closings' = PAIR.mapBy(p => NO_CLOSING),
  }
  action keepDay = all { issued' = issued, says' = says, late' = late, closed' = closed, atClose' = atClose, lateAtClose' = lateAtClose }
  action count(u: Set[int], x: Set[int], o: Set[int]): bool = all {
    used' = u, excess' = x, other' = o, everUsed' = everUsed.union(u), everExcess' = everExcess.union(x),
  }
  action keepCount = count(used, excess, other)

  // 数え方。別の人だったと決めた入場を外し、先に使い終えたとした入場は動かさず、空いている回数に、残りの入場を時刻の早い順に当てる。
  action countAll(s: Set[int], before: Set[int]): bool = {
    val o = toldOther(s)
    val kept = before.exclude(o)
    val waiting = s.exclude(o).exclude(kept)
    val more = earliest(waiting, issued - kept.size())
    count(kept.union(more), waiting.exclude(more), o)
  }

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
        // 締めた後に見つかった記録も、同じ数え方で足す。
        else countAll(stored.union(Set(e)), used),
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
      closed' = true, atClose' = stored, lateAtClose' = late, issued' = issued, says' = says, late' = late,
      countAll(stored, Set()),
    },
  }

  action passDeadline = all {
    not(late), late' = true, issued' = issued, says' = says, closed' = closed, atClose' = atClose, lateAtClose' = lateAtClose,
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
    used.intersect(excess) == Set(), used.union(excess).intersect(other) == Set(),
    closed implies used.union(excess).union(other) == stored,
  }
  // 右の答えは、届いた順をどこにも使わない。
  val countedByTime = (closed and arrivedLater == Set()) implies used == earliest(atClose.exclude(toldOther(atClose)), issued)
  // 別の人だったと決めた入場で、持ち主の1回を減らさない。
  val otherNeverUsed = closed implies used.intersect(toldOther(stored)) == Set()
  val leftOutOnlyWhenFull = excess != Set() implies used.size() == issued
  val closesCompleteOrLate = closed implies atClose == ENTRIES or lateAtClose
  // 答えた数え方が変わるのは、別の人だったという決定が届いたときだけである。
  val decidedStays = everUsed.subseteq(used.union(other)) and (other == Set() implies everExcess.subseteq(excess))

  // 重なりが起きる例
  pure val NONE: int -> int = Map(1 -> 0, 2 -> 0, 3 -> 0)
  action arrive(p: int, e: int): bool = readArrival(p, e).then(commitArrival(p))
  // 重なりの無い一日。三件が時刻と違う順に届き、そろって締める。
  run ordinaryDayTest =
    initWith(2, NONE).then(arrive(1, 3)).then(arrive(1, 1)).then(arrive(1, 2)).then(readClosing(1)).then(commitClosing(1))
      .expect(closed and not(late) and used == Set(1, 2) and excess == Set(3))
  // BDD-ADMISSION-COUNT-008：締める処理が2だけだと読んだ後に、時刻の早い1が届く。
  run arrivedWhileClosingTest =
    initWith(1, NONE).then(arrive(1, 3)).then(arrive(1, 2)).then(readClosing(1)).then(arrive(1, 1)).then(commitClosing(1))
      .expect(closed and used == Set(1) and excess == Set(2, 3))
  // BDD-ADMISSION-COUNT-009：同じ記録の二つの受け取りが、どちらも「まだ無い」と読む。
  run sameRecordTwiceTest =
    initWith(1, NONE).then(readArrival(1, 1)).then(readArrival(2, 1)).then(commitArrival(1)).then(commitArrival(2))
      .expect(rows.get(1) == 1 and arrivals.get(2) == NO_ARRIVAL)
  // BDD-ADMISSION-COUNT-016：締める前だと読んだ受け取りが、期限に締めた後で確定する。残りが無いので、超えたになる。
  run closedWhileArrivingTest =
    initWith(1, NONE).then(arrive(1, 2)).then(passDeadline).then(readArrival(1, 1)).then(readClosing(1)).then(commitClosing(1)).then(commitArrival(1))
      .expect(used == Set(2) and excess == Set(1))
  // BDD-ADMISSION-COUNT-016：同じ重なりで、残りがあれば、使い終えたになる。
  run closedWhileArrivingWithRoomTest =
    initWith(2, NONE).then(arrive(1, 2)).then(passDeadline).then(readArrival(1, 1)).then(readClosing(1)).then(commitClosing(1)).then(commitArrival(1))
      .expect(used == Set(1, 2) and excess == Set())
  // BDD-ADMISSION-COUNT-017：2回のうち1回を使い終えて締めた後に見つかった二件が、どちらも「残りが1回ある」と読む。
  run twoLateRecordsTest =
    initWith(2, NONE).then(arrive(1, 1)).then(passDeadline).then(readClosing(1)).then(commitClosing(1)).then(readArrival(1, 2)).then(readArrival(2, 3))
      .then(commitArrival(1)).then(commitArrival(2)).expect(used == Set(1, 2) and excess == Set(3))
  // BDD-ADMISSION-COUNT-004：期限の前に、一件が足りないまま締めようとする。締まらず、届いた記録はまだ決めていないままである。
  run closeBeforeCompleteTest =
    initWith(1, NONE).then(arrive(1, 1)).then(arrive(1, 2)).then(readClosing(1)).then(commitClosing(1))
      .expect(not(closed) and used == Set() and excess == Set() and stored == Set(1, 2))
  // 二人が続けて締めても、先に決まった数え方は変わらない。
  run closedTwiceTest =
    initWith(1, NONE).then(passDeadline).then(arrive(1, 2)).then(readClosing(1)).then(readClosing(2)).then(commitClosing(1)).then(arrive(1, 1))
      .then(commitClosing(2)).expect(used == Set(2) and excess == Set(1))
  // BDD-ADMISSION-COUNT-038：11時5分に別の人が入り、窓口係がそう決めて、持ち主を入れた。使い終えたのは、持ち主の入場である。
  run otherFirstTest =
    initWith(1, Map(1 -> 0, 2 -> 1, 3 -> 0)).then(arrive(1, 1)).then(arrive(1, 2)).then(arrive(1, 3)).then(readClosing(1)).then(commitClosing(1))
      .expect(other == Set(1) and used == Set(2) and excess == Set(3))
  // 決定の入った記録が、締めた後に届く。先の入場を外し、空いた1回に、持ち主の入場を当てる。
  run otherToldLaterTest =
    initWith(1, Map(1 -> 0, 2 -> 1, 3 -> 0)).then(arrive(1, 1)).then(passDeadline).then(readClosing(1)).then(commitClosing(1)).expect(used == Set(1))
      .then(arrive(1, 2)).expect(other == Set(1) and used == Set(2) and excess == Set())
}
