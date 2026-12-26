// 電波の届かない二つの入口が、同じ一枚の権利で人を入れ、後で記録を合わせる（直す前）。
// 数と捨てたものは「離れた入口の記録.qnt」と同じである。権利の側の記録の受け方だけが違う三つの案を並べる。
//
//   quint run "離れた入口の記録_直す前.qnt" --step=stepCountAsUsed --invariant=neverUsedTwice
//     → 違反。入口が入れた時に使い終えたと決めると、二つの入口の1回ずつが、1回の権利の2回になる。
//   quint run "離れた入口の記録_直す前.qnt" --step=stepDropExcess --invariant=everyEntryCounted
//     → 違反。超えた記録を断って捨てると、入った人が、どこにも数えられない。
//   quint run "離れた入口の記録_直す前.qnt" --step=stepDropExcess --invariant=neverUsedTwice
//     → 違反なし。使い終えた回数だけを見ていると、捨てた記録に気づけない。
//   quint run "離れた入口の記録_直す前.qnt" --step=stepSecondIsExcess --invariant=excessOnlyWhenOver
//     → 違反。二度目の入場をすべて超えたとみなすと、回数券の正しい二度目まで取り消しを待つ。
module offline_admission_before {
  type Entry = (str, int)
  pure val GATES: Set[str] = Set("down", "up")

  var issued: int
  var admitted: str -> int
  var onTheWay: Set[Entry]
  var used: Set[Entry]
  var awaiting: Set[Entry]

  action init = {
    nondet n = Set(1, 2).oneOf()
    all { issued' = n, admitted' = GATES.mapBy(_ => 0), onTheWay' = Set(), used' = Set(), awaiting' = Set() }
  }
  // 入口の側は、直した後と同じである。どちらの入口も、手元の名簿で正しく決めている。
  action admit = {
    nondet g = GATES.oneOf()
    all {
      admitted.get(g) < issued, admitted' = admitted.setBy(g, n => n + 1),
      onTheWay' = onTheWay.union(Set((g, admitted.get(g) + 1))),
      issued' = issued, used' = used, awaiting' = awaiting,
    }
  }
  action take(e: Entry, asUsed: bool, asAwaiting: bool): bool = all {
    onTheWay' = onTheWay.exclude(Set(e)),
    used' = if (asUsed) used.union(Set(e)) else used,
    awaiting' = if (asAwaiting) awaiting.union(Set(e)) else awaiting,
    issued' = issued, admitted' = admitted,
  }

  // 案1：届いた記録を、すべて使い終えたとする。
  action countAsUsed = all { onTheWay != Set(), nondet e = onTheWay.oneOf() take(e, true, false) }
  // 案2：残りが無ければ、記録を断って捨てる。
  action dropExcess = all { onTheWay != Set(), nondet e = onTheWay.oneOf() take(e, used.size() < issued, false) }
  // 案3：同じ権利の二度目からの記録を、すべて取り消しを待つとする。
  action secondIsExcess = all { onTheWay != Set(), nondet e = onTheWay.oneOf() take(e, used == Set(), used != Set()) }

  action step = stepCountAsUsed
  action stepCountAsUsed = any { admit, countAsUsed }
  action stepDropExcess = any { admit, dropExcess }
  action stepSecondIsExcess = any { admit, secondIsExcess }

  val neverUsedTwice = used.size() <= issued
  val everyEntryCounted =
    GATES.fold(0, (sum, g) => sum + admitted.get(g)) == used.size() + onTheWay.size() + awaiting.size()
  // 取り消しを待つのは、発行した回数を使い終えた後だけである。
  val excessOnlyWhenOver = awaiting != Set() implies used.size() == issued
}
