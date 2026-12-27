// 記録の到着と締めの重なり.qnt で、決まりを、一つずつ変える。w が、変えた決まりの名前である。asAgreed は、今の決まりと同じに動く。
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
  var excess: Set[int]               // 発行した回数を超えた
  var everUsed: Set[int]             // 一度でも使い終えたになった記録（検査のためだけに持つ）
  var everExcess: Set[int]           // 一度でも超えたになった記録（検査のためだけに持つ）
  var arrivals: int -> Arrival       // 読み終えて、まだ確定していない、記録の受け取り
  var closings: int -> Closing       // 読み終えて、まだ確定していない、締める処理

  val stored = ENTRIES.filter(e => rows.get(e) > 0)

  action init = { nondet n = Set(1, 2).oneOf() initWith(n) }
  action initWith(n: int): bool = all {
    issued' = n, late' = false, rows' = ENTRIES.mapBy(e => 0), closed' = false, atClose' = Set(), lateAtClose' = false,
    used' = Set(), excess' = Set(), everUsed' = Set(), everExcess' = Set(),
    arrivals' = PAIR.mapBy(p => NO_ARRIVAL), closings' = PAIR.mapBy(p => NO_CLOSING),
  }
  action keepDay = all { issued' = issued, late' = late, closed' = closed, atClose' = atClose, lateAtClose' = lateAtClose }
  action count(u: Set[int], x: Set[int]): bool = all {
    used' = u, excess' = x, everUsed' = everUsed.union(u), everExcess' = everExcess.union(x),
  }
  action keepCount = count(used, excess)

  // 受け取りの、読む一歩。同じ記録は何度でも届く。
  action readArrival(p: int, e: int): bool = all {
    arrivals.get(p) == NO_ARRIVAL,
    arrivals' = arrivals.set(p, { entry: e, stored: rows.get(e) > 0, closed: closed, room: used.size() < issued }),
    rows' = rows, closings' = closings, keepDay, keepCount,
  }
  // 受け取りの、確定する一歩。
  action commitArrival(w: str, p: int): bool = {
    val read = arrivals.get(p)
    val e = read.entry
    val room = if (w == "roomAsRead") read.room else used.size() < issued
    all {
      read != NO_ARRIVAL, arrivals' = arrivals.set(p, NO_ARRIVAL), closings' = closings, keepDay,
      if (if (w == "storeAsRead") read.stored else stored.contains(e)) all { rows' = rows, keepCount }
      else all {
        rows' = rows.setBy(e, n => n + 1),
        if (not(if (w == "closedAsRead") read.closed else closed)) {
          if (w == "firstArrived" and used.size() < issued) count(used.union(Set(e)), excess) else keepCount
        }
        else if (w == "lateIgnoresRoom" or (room and w != "lateNeverUsed")) count(used.union(Set(e)), excess)
        else count(used, excess.union(Set(e))),
      },
    }
  }

  // 締める処理の、読む一歩。
  action readClosing(p: int): bool = all {
    not(closed), not(closings.get(p).busy),
    closings' = closings.set(p, { busy: true, seen: stored }),
    rows' = rows, arrivals' = arrivals, keepDay, keepCount,
  }
  // 締める処理の、確定する一歩。
  action commitClosing(w: str, p: int): bool = {
    val s = if (w == "countAsRead") closings.get(p).seen else stored
    val counted =
      if (w == "firstArrived") used
      else if (w == "countAll") s
      else if (w == "onlyFirst") earliest(s, 1)
      else earliest(s, issued)
    all {
      closings.get(p).busy, closings' = closings.set(p, NO_CLOSING), rows' = rows, arrivals' = arrivals,
      if ((closed and w != "closeAgain") or (w != "closeEarly" and stored != ENTRIES and not(late))) all { keepDay, keepCount }
      else all {
        closed' = true, atClose' = stored, lateAtClose' = late, issued' = issued, late' = late,
        count(counted, if (w == "dropExcess") Set() else s.exclude(counted)),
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
  action plan(w: str): bool = {
    nondet p = PAIR.oneOf()
    any { others, commitArrival(w, p), commitClosing(w, p) }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")               // 決まりを変えない。どの性質も通る
  action stepFirstArrived = plan("firstArrived")       // 届いた時に、残りがあれば使い終えたとする
  action stepCountAll = plan("countAll")               // 締める時に、残っている記録をすべて使い終えたとする
  action stepOnlyFirst = plan("onlyFirst")             // 発行した回数を見ず、二件めからを超えたとする
  action stepDropExcess = plan("dropExcess")           // 締める時に、超えた入場をどこにも残さない
  action stepLateIgnoresRoom = plan("lateIgnoresRoom") // 締めた後に見つかった記録を、残りを見ずに使い終えたとする
  action stepCountAsRead = plan("countAsRead")         // 締める処理が、読んだ記録のまま数える
  action stepStoreAsRead = plan("storeAsRead")         // 受け取りが、「まだ無い」と読んだまま足す
  action stepClosedAsRead = plan("closedAsRead")       // 受け取りが、締めたかを読み直さない
  action stepRoomAsRead = plan("roomAsRead")           // 締めた後の受け取りが、残りを読み直さない
  action stepLateNeverUsed = plan("lateNeverUsed")     // 締めた後の受け取りが、残りを見ずに、超えたとする
  action stepCloseAgain = plan("closeAgain")           // もう締めた日を、締め直す
  action stepCloseEarly = plan("closeEarly")           // 記録がそろったかを確かめずに締める

  val usedWithinIssued = used.size() <= issued
  val oneRowEach = ENTRIES.forall(e => rows.get(e) <= 1)
  val everyRecordCounted = and {
    used.intersect(excess) == Set(),
    closed implies used.union(excess) == stored,
  }
  // 右の答えは、届いた順をどこにも使わない。
  val countedByTime = closed implies used.intersect(atClose) == earliest(atClose, issued)
  val leftOutOnlyWhenFull = excess != Set() implies used.size() == issued
  val closesCompleteOrLate = closed implies atClose == ENTRIES or lateAtClose
  val decidedStays = everUsed.subseteq(used) and everExcess.subseteq(excess)
}
