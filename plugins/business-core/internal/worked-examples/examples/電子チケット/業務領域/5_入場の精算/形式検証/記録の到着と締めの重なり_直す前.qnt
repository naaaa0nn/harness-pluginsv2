// 記録が届くことと、その日を締めることが重なっても、届いた記録がどれも一度だけ数えられるか（直す前）。
// 状態、数、捨てたもの、性質と決まりの対応は「記録の到着と締めの重なり.qnt」と同じである。
// 案1、案2、案4、案5は、確定の時点で確かめ直すことを一つだけやめた形、案3、案6、案7は、決まりを一つだけ外した形である。
//
//   quint run "記録の到着と締めの重なり_直す前.qnt" --step=stepCountAsRead --invariant=everyRecordCounted
//     → 違反。締める処理が読んだ後に届いた記録が、どの数え方にも入らない（BDD-ADMISSION-SETTLEMENT-008、状態不変条件2）。
//   quint run "記録の到着と締めの重なり_直す前.qnt" --step=stepCountAsRead --invariant=countedByTime
//     → 違反。後の入場を使い終えたとし、先の入場が漏れる（BDD-ADMISSION-SETTLEMENT-008）。
//   quint run "記録の到着と締めの重なり_直す前.qnt" --step=stepStoreAsRead --invariant=oneRowEach
//     → 違反。同じ記録の二つの受け取りが、どちらも「まだ無い」と読み、二件になる（BDD-ADMISSION-SETTLEMENT-009）。
//   quint run "記録の到着と締めの重なり_直す前.qnt" --step=stepCloseAgain --invariant=decidedStays
//     → 違反。もう締めた日を締め直すと、締めた後に見つかった記録も並べ直し、一度決めた数え方が変わる（遷移制約）。
//   quint run "記録の到着と締めの重なり_直す前.qnt" --step=stepRoomAsRead --invariant=usedWithinIssued
//     → 違反。締めた後に見つかった二件が、同じ残り1回を使う（状態不変条件1）。
//   quint run "記録の到着と締めの重なり_直す前.qnt" --step=stepClosedAsRead --invariant=everyRecordCounted
//     → 違反。受け取りが、締めたかどうかを読み直さないと、期限に締めた直後に確定した記録が漏れる（BDD-ADMISSION-SETTLEMENT-016）。
//   quint run "記録の到着と締めの重なり_直す前.qnt" --step=stepLateNeverUsed --invariant=leftOutOnlyWhenFull
//     → 違反。締めた後の記録を、残りを見ずに主催者の負担とすると、残りがある人の入場が使い終えたにならない（BDD-ADMISSION-SETTLEMENT-016）。
//   quint run "記録の到着と締めの重なり_直す前.qnt" --step=stepCloseEarly --invariant=closesCompleteOrLate
//     → 違反。記録がそろったかを確かめないと、期限の前に、足りない記録があるまま締める（BDD-ADMISSION-SETTLEMENT-004）。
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
        else if (looksRoom and if (freshRoom) used.size() < issued else read.room) count(used.union(Set(e)), checking, notCounted)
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
  // 締める処理の、確定する一歩。freshRecords が偽なら、読んだ記録のまま数える。
  // again が真なら、もう締めてあっても数え直す。waits が偽なら、記録がそろったかを確かめない。
  action commitClosing(p: int, freshRecords: bool, again: bool, waits: bool): bool = {
    val s = if (freshRecords) stored else closings.get(p).seen
    all {
      closings.get(p).busy, closings' = closings.set(p, NO_CLOSING), rows' = rows, arrivals' = arrivals,
      if ((closed and not(again)) or (waits and stored != ENTRIES and not(late))) all { keepDay, keepCount }
      else all {
        closed' = true, atClose' = stored, lateAtClose' = late, issued' = issued, late' = late,
        count(earliest(s, issued), s.exclude(earliest(s, issued)), if (closed) Set() else notCounted),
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
  action step = stepCountAsRead
  // 案1：締める処理が、読んだ記録のまま数える。
  action stepCountAsRead = { nondet p = PAIR.oneOf() any { others, commitArrival(p, true, true, true, true), commitClosing(p, false, false, true) } }
  // 案2：受け取りが、「まだ無い」と読んだまま足す。
  action stepStoreAsRead = { nondet p = PAIR.oneOf() any { others, commitArrival(p, false, true, true, true), commitClosing(p, true, false, true) } }
  // 案3：もう締めた日を、締め直す。
  action stepCloseAgain = { nondet p = PAIR.oneOf() any { others, commitArrival(p, true, true, true, true), commitClosing(p, true, true, true) } }
  // 案4：締めた後の受け取りが、「残りがある」と読んだまま使い終えたとする。
  action stepRoomAsRead = { nondet p = PAIR.oneOf() any { others, commitArrival(p, true, true, false, true), commitClosing(p, true, false, true) } }
  // 案5：受け取りが、締めたかどうかを読み直さない。
  action stepClosedAsRead = { nondet p = PAIR.oneOf() any { others, commitArrival(p, true, false, true, true), commitClosing(p, true, false, true) } }
  // 案6：締めた後の受け取りが、残りを見ずに、数えないと決める。
  action stepLateNeverUsed = { nondet p = PAIR.oneOf() any { others, commitArrival(p, true, true, true, false), commitClosing(p, true, false, true) } }
  // 案7：記録がそろったかを確かめずに締める。
  action stepCloseEarly = { nondet p = PAIR.oneOf() any { others, commitArrival(p, true, true, true, true), commitClosing(p, true, false, false) } }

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
}
