// 記録の到着と締めの重なり.qnt で、確定する時に確かめる条件を、一つずつ外す。asAgreed は、今の決まりと同じに動く。
// 状態、数、性質の意味は、記録の到着と締めの重なり.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module arrival_and_closing_before {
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
  var organizer: Set[int]
  var everUsed: Set[int]             // 一度でも使い終えたになった記録（検査のためだけに持つ）
  var everOrganizer: Set[int]       // 一度でも主催者が負うと決めた記録（検査のためだけに持つ）
  var arrivals: int -> Arrival       // 読み終えて、まだ確定していない、記録の受け取り
  var closings: int -> Closing       // 読み終えて、まだ確定していない、締める処理

  val stored = ENTRIES.filter(e => rows.get(e) > 0)

  action init = { nondet n = Set(1, 2).oneOf() initWith(n) }
  action initWith(n: int): bool = all {
    issued' = n, late' = false, rows' = ENTRIES.mapBy(e => 0), closed' = false, atClose' = Set(), lateAtClose' = false,
    used' = Set(), checking' = Set(), organizer' = Set(), everUsed' = Set(), everOrganizer' = Set(),
    arrivals' = PAIR.mapBy(p => NO_ARRIVAL), closings' = PAIR.mapBy(p => NO_CLOSING),
  }
  action keepDay = all { issued' = issued, late' = late, closed' = closed, atClose' = atClose, lateAtClose' = lateAtClose }
  action count(u: Set[int], c: Set[int], n: Set[int]): bool = all {
    used' = u, checking' = c, organizer' = n, everUsed' = everUsed.union(u), everOrganizer' = everOrganizer.union(n),
  }
  action keepCount = count(used, checking, organizer)

  // 受け取りの、読む一歩。同じ記録は何度でも届く。
  action readArrival(p: int, e: int): bool = all {
    arrivals.get(p) == NO_ARRIVAL,
    arrivals' = arrivals.set(p, { entry: e, stored: rows.get(e) > 0, closed: closed, room: used.size() < issued }),
    rows' = rows, closings' = closings, keepDay, keepCount,
  }
  // 受け取りの、確定する一歩。freshX が真なら確定の時点の値、偽なら読んだ値で判定する。looksRoom が偽なら、残りを見ない。
  action commitArrival(p: int, freshStored: bool, freshClosed: bool, freshRoom: bool, looksRoom: bool): bool = {
    val read = arrivals.get(p)
    val e = read.entry
    all {
      read != NO_ARRIVAL, arrivals' = arrivals.set(p, NO_ARRIVAL), closings' = closings, keepDay,
      if (if (freshStored) stored.contains(e) else read.stored) all { rows' = rows, keepCount }
      else all {
        rows' = rows.setBy(e, n => n + 1),
        if (not(if (freshClosed) closed else read.closed)) keepCount
        else if (looksRoom and if (freshRoom) used.size() < issued else read.room) count(used.union(Set(e)), checking, organizer)
        else count(used, checking, organizer.union(Set(e))),
      },
    }
  }

  // 締める処理の、読む一歩。
  action readClosing(p: int): bool = all {
    not(closed), not(closings.get(p).busy),
    closings' = closings.set(p, { busy: true, seen: stored }),
    rows' = rows, arrivals' = arrivals, keepDay, keepCount,
  }
  // 締める処理の、確定する一歩。freshRecords が偽なら、読んだ記録のまま数える。
  // again が真なら、もう締めてあっても数え直す。waits が偽なら、記録がそろったかを確かめない。
  action commitClosing(p: int, freshRecords: bool, again: bool, waits: bool): bool = {
    val s = if (freshRecords) stored else closings.get(p).seen
    all {
      closings.get(p).busy, closings' = closings.set(p, NO_CLOSING), rows' = rows, arrivals' = arrivals,
      if ((closed and not(again)) or (waits and stored != ENTRIES and not(late))) all { keepDay, keepCount }
      else all {
        closed' = true, atClose' = stored, lateAtClose' = late, issued' = issued, late' = late,
        count(earliest(s, issued), s.exclude(earliest(s, issued)), if (closed) Set() else organizer),
      },
    }
  }

  action passDeadline = all {
    not(late), late' = true, issued' = issued, closed' = closed, atClose' = atClose, lateAtClose' = lateAtClose,
    rows' = rows, arrivals' = arrivals, closings' = closings, keepCount,
  }
  action stutter = all { keepDay, keepCount, rows' = rows, arrivals' = arrivals, closings' = closings }

  action others = {
    nondet p = PAIR.oneOf()
    nondet e = ENTRIES.oneOf()
    any { readArrival(p, e), readClosing(p), passDeadline, stutter }
  }
  // storedNow、closedNow、roomNow、recordsNow は、確定する時に確かめ直すか。偽なら、読んだ時のままにする。
  action plan(storedNow: bool, closedNow: bool, roomNow: bool, looksRoom: bool, recordsNow: bool, again: bool, waits: bool): bool = {
    nondet p = PAIR.oneOf()
    any { others, commitArrival(p, storedNow, closedNow, roomNow, looksRoom), commitClosing(p, recordsNow, again, waits) }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan(true, true, true, true, true, false, true) // 決まりを変えない。どの性質も通る
  action stepCountAsRead = plan(true, true, true, true, false, false, true) // 締める処理が、読んだ記録のまま数える
  action stepStoreAsRead = plan(false, true, true, true, true, false, true) // 受け取りが、「まだ無い」と読んだまま足す
  action stepClosedAsRead = plan(true, false, true, true, true, false, true) // 受け取りが、締めたかを読み直さない
  action stepRoomAsRead = plan(true, true, false, true, true, false, true) // 締めた後の受け取りが、残りを読み直さない
  action stepLateNeverUsed = plan(true, true, true, false, true, false, true) // 締めた後の受け取りが、残りを見ずに、主催者が負うとする
  action stepCloseAgain = plan(true, true, true, true, true, true, true) // もう締めた日を、締め直す
  action stepCloseEarly = plan(true, true, true, true, true, false, false) // 記録がそろったかを確かめずに締める

  val usedWithinIssued = used.size() <= issued
  val oneRowEach = ENTRIES.forall(e => rows.get(e) <= 1)
  val everyRecordCounted = and {
    used.intersect(checking) == Set(), used.intersect(organizer) == Set(), checking.intersect(organizer) == Set(),
    closed implies used.union(checking).union(organizer) == stored,
  }
  // 右の答えは、届いた順をどこにも使わない。
  val countedByTime = closed implies used.intersect(atClose) == earliest(atClose, issued)
  val leftOutOnlyWhenFull = checking.union(organizer) != Set() implies used.size() == issued
  val closesCompleteOrLate = closed implies atClose == ENTRIES or lateAtClose
  val decidedStays = everUsed.subseteq(used) and everOrganizer.subseteq(organizer)
}
