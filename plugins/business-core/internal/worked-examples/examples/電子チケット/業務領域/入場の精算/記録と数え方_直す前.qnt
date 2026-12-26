// 二つの入口の記録が、どの順に届いても数え方が一つに決まり、不正でない人が不正と決められないか（直す前）。
// 数と捨てたものは「記録と数え方.qnt」と同じである。残し方と決め方だけが違う四つの案を並べる。
//
//   quint run "記録と数え方_直す前.qnt" --step=stepFirstArrived --invariant=sameWhateverOrder
//     → 違反。先に届いたほうを使い終えたとすると、届く順で答えが変わる。
//   quint run "記録と数え方_直す前.qnt" --step=stepResultOnly --invariant=nothingLost
//     → 違反。数え方の結果だけを残し、超えた記録を捨てると、二度の入場があったことが消える。
//   quint run "記録と数え方_直す前.qnt" --step=stepResultOnly --invariant=usedWithinIssued
//     → 違反なし。使い終えた回数だけを見ていると、捨てた記録に気づけない。
//   quint run "記録と数え方_直す前.qnt" --step=stepRecordsOnly --invariant=usedWithinIssued
//     → 違反。記録だけを残し、届いた入場をどれも使い終えたと読むと、発行した回数を超える。
//   quint run "記録と数え方_直す前.qnt" --step=stepAccuseEarly --invariant=neverAccuseReturned
//     → 違反。退場の記録を待たずに決めると、退場して戻った人を不正とする。
module settlement_before {
  pure val ENTRIES: Set[int] = Set(1, 2, 3)
  pure val CLOCKS: Set[int -> int] = ENTRIES.setOfMaps(ENTRIES).filter(c => tuples(ENTRIES, ENTRIES).forall(p => p._1 == p._2 or c.get(p._1) != c.get(p._2)))
  pure def earliest(s: Set[int], c: int -> int, n: int): Set[int] = s.filter(e => s.filter(x => c.get(x) < c.get(e)).size() < n)

  var issued: int
  var clock: int -> int
  var truth: str
  var arrived: Set[int]        // 届いたことのある記録
  var exitArrived: bool
  var records: Set[int]        // 残っている記録
  var used: Set[int]
  var fraud: Set[int]

  action init = {
    nondet n = Set(1, 2).oneOf()
    nondet c = CLOCKS.oneOf()
    nondet t = Set("again", "other").oneOf()
    all {
      issued' = n, clock' = c, truth' = t, arrived' = Set(), exitArrived' = false, records' = Set(), used' = Set(), fraud' = Set(),
    }
  }
  action take(e: int, keep: bool, asUsed: bool): bool = all {
    not(arrived.contains(e)), arrived' = arrived.union(Set(e)),
    records' = if (keep) records.union(Set(e)) else records, used' = if (asUsed) used.union(Set(e)) else used,
    issued' = issued, clock' = clock, truth' = truth, exitArrived' = exitArrived, fraud' = fraud,
  }
  action receiveExit = all {
    truth == "again", exitArrived' = true, issued' = issued, clock' = clock, truth' = truth, arrived' = arrived, records' = records, used' = used, fraud' = fraud,
  }
  // 案4：二度目の入場があり、退場の記録がまだ見えなければ、不正とする。
  action accuse(e: int): bool = all {
    records.exclude(used).contains(e), not(exitArrived), fraud' = fraud.union(Set(e)),
    issued' = issued, clock' = clock, truth' = truth, arrived' = arrived, exitArrived' = exitArrived, records' = records, used' = used,
  }

  action step = stepFirstArrived
  // 案1：届いた時に、残りがあれば使い終えたとする。
  action stepFirstArrived = { nondet e = ENTRIES.oneOf() take(e, true, used.size() < issued) }
  // 案2：残りがある時だけ、記録も残す。
  action stepResultOnly = { nondet e = ENTRIES.oneOf() take(e, used.size() < issued, used.size() < issued) }
  // 案3：数え方を決めず、残っている記録をそのまま使った回数と読む。
  action stepRecordsOnly = { nondet e = ENTRIES.oneOf() take(e, true, true) }
  action stepAccuseEarly = { nondet e = ENTRIES.oneOf() any { take(e, true, used.size() < issued), receiveExit, accuse(e) } }

  val usedWithinIssued = used.size() <= issued
  val sameWhateverOrder = arrived == ENTRIES implies used == earliest(ENTRIES, clock, issued)
  val nothingLost = records == arrived
  val neverAccuseReturned = truth == "again" implies fraud == Set()
}
