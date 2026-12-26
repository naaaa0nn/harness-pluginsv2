// 本部のシステムと通信できない二つの入口が、同じ一つの権利で人を入れ、後で記録を合わせる（直す前）。
// 確かめる決まり、性質、捨てたものは「オフライン入場の記録.qnt」と同じである。そこから、条件を一つずつ外した形を並べる。
//
//   quint run "オフライン入場の記録_直す前.qnt" --step=stepSettleAll --invariant=usedWithinIssued
//     → 違反。二つの入口の1回ずつが、1回の権利の2回になる。
//   quint run "オフライン入場の記録_直す前.qnt" --step=stepLateAsUsed --invariant=usedWithinIssued
//     → 違反。締めた時に使い切った権利が、遅れて届いた記録で、もう一度使われる。
//   quint run "オフライン入場の記録_直す前.qnt" --step=stepDropExcess --invariant=everyEntryCounted
//     → 違反。入った人が、どこにも数えられない。
//   quint verify "オフライン入場の記録_直す前.qnt" --backend=tlc --step=stepDropExcess --invariants usedWithinIssued → 違反なし。使い終えた回数だけを見ていると、捨てた記録に気づけない
//   quint run "オフライン入場の記録_直す前.qnt" --step=stepDropLate --invariant=everyEntryCounted
//     → 違反。遅れて届いた入場が、どこにも数えられない。
//   quint run "オフライン入場の記録_直す前.qnt" --step=stepAgainAsNew --invariant=everyEntryCounted
//     → 違反。使い終えた入場が、数えないと決めた入場にも入り、二度数えられる。
//   quint run "オフライン入場の記録_直す前.qnt" --step=stepSecondIsExcess --invariant=excessOnlyWhenOver
//     → 違反。2回の権利の、正しい二度目まで疑われる。
//   quint verify "オフライン入場の記録_直す前.qnt" --backend=tlc --step=stepSettleWhileOpen --invariants usedWithinIssued everyEntryCounted excessOnlyWhenOver → 違反なし。締めた後に届いた記録も、残りを見て数えるので、締める時刻は回数に響かない
//   quint run "オフライン入場の記録_直す前.qnt" --step=stepPaidAsUsed --invariant=usedWithinIssued
//     → 違反。買い足した一回を、元の権利の使い終えた回数に加えると、発行した回数を超える。
//   quint run "オフライン入場の記録_直す前.qnt" --step=stepPaidForgotten --invariant=everyEntryCounted
//     → 違反。買い足した入場を、調べているから外すだけで、どこにも残さないと、入った人が数えられない。
module offline_admission_before {
  type Entry = (str, int)   // 入口の名前と、通し番号
  pure val GATES: Set[str] = Set("down", "up")
  pure val ENTRIES: Set[Entry] = tuples(GATES, Set(1, 2))

  var issued: int             // 発行した回数。朝の名簿の残りも、これと同じである
  // 入口の側
  var open: bool
  var admitted: str -> int    // 入口ごとに、入れた回数
  // 届く途中と、精算の側
  var onTheWay: Set[Entry]
  var arrived: Set[Entry]     // 届いたが、まだ締めていない
  var closed: bool
  var used: Set[Entry]
  var checking: Set[Entry]
  var counted: Set[Entry]     // 数えると決めた。買い足した一回分の入場である
  var notCounted: Set[Entry]

  action init = {
    nondet n = Set(1, 2).oneOf()
    initWith(n)
  }
  action initWith(n: int): bool = all {
    issued' = n, open' = true, admitted' = GATES.mapBy(_ => 0), closed' = false,
    onTheWay' = Set(), arrived' = Set(), used' = Set(), checking' = Set(), counted' = Set(), notCounted' = Set(),
  }
  action keepGates = all { issued' = issued, open' = open, admitted' = admitted }

  // 入口の側。名簿の残りと、この入口が入れた回数だけを見る。
  action admit(g: str): bool = all {
    open, admitted.get(g) < issued,
    admitted' = admitted.setBy(g, n => n + 1),
    onTheWay' = onTheWay.union(Set((g, admitted.get(g) + 1))),
    issued' = issued, open' = open, arrived' = arrived, closed' = closed, used' = used, checking' = checking, counted' = counted, notCounted' = notCounted,
  }
  action closeGates = all {
    open, open' = false, issued' = issued, admitted' = admitted,
    onTheWay' = onTheWay, arrived' = arrived, closed' = closed, used' = used, checking' = checking, counted' = counted, notCounted' = notCounted,
  }

  // 精算の側。締めるまでは、届いた記録を置くだけである。期限に締めた後に届けば、残りがあれば使い終え、無ければ数えない。
  action receive(e: Entry): bool = all {
    onTheWay.contains(e), onTheWay' = onTheWay.exclude(Set(e)), keepGates, closed' = closed, checking' = checking, counted' = counted,
    arrived' = if (closed) arrived else arrived.union(Set(e)),
    used' = if (closed and used.size() < issued) used.union(Set(e)) else used,
    notCounted' = if (closed and used.size() >= issued) notCounted.union(Set(e)) else notCounted,
  }
  // 同じ入口の同じ番号が、もう一度届く。何も変えない。
  action receiveAgain(e: Entry): bool = all {
    arrived.union(used).union(checking).union(counted).union(notCounted).contains(e), same,
  }
  // 閉場の後に締める。記録がそろったかは見ないので、期限に締める場合も含む。そろうまで待つ決まりは、ここでは調べない。
  // 発行した回数までを使い終えたとし、残りを調べる。
  action settleDay = {
    nondet chosen = arrived.powerset().filter(s => s.size() == (if (arrived.size() < issued) arrived.size() else issued)).oneOf()
    all {
      not(open), not(closed), closed' = true, keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, checking' = arrived.exclude(chosen), counted' = counted, notCounted' = notCounted,
    }
  }
  action putAway(e: Entry): bool = all {
    checking.contains(e), checking' = checking.exclude(Set(e)), counted' = counted, notCounted' = notCounted.union(Set(e)),
    keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, used' = used,
  }
  // 持ち主が一回分を買い足す。発行した回数にも、使い終えた回数にも加えない。
  action payExtra(e: Entry): bool = all {
    checking.contains(e), checking' = checking.exclude(Set(e)), counted' = counted.union(Set(e)), notCounted' = notCounted,
    keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, used' = used,
  }
  action same = all {
    keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, used' = used, checking' = checking, counted' = counted, notCounted' = notCounted,
  }

  action receiveAny = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receive(e) }
  action payExtraAny = all { checking != Set(), nondet e = checking.oneOf() payExtra(e) }
  action putAwayAny = all { checking != Set(), nondet e = checking.oneOf() putAway(e) }
  action step = stepSettleAll

  // 案1：締める時に、届いた記録を、すべて使い終えたとする。
  action settleAll = {
    nondet chosen = arrived.powerset().filter(s => s == arrived).oneOf()
    all {
      not(open), not(closed), closed' = true, keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, checking' = arrived.exclude(chosen), counted' = counted, notCounted' = notCounted,
    }
  }
  action stepSettleAll = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleAll, putAwayAny, payExtraAny, same }
  }
  // 案2：締めた後に届いた記録を、残りを見ずに使い終えたとする。
  action receiveAsUsed(e: Entry): bool = all {
    onTheWay.contains(e), onTheWay' = onTheWay.exclude(Set(e)), keepGates, closed' = closed, checking' = checking, counted' = counted,
    arrived' = if (closed) arrived else arrived.union(Set(e)),
    used' = if (closed) used.union(Set(e)) else used,
    notCounted' = notCounted,
  }
  action receiveAnyAsUsed = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receiveAsUsed(e) }
  action stepLateAsUsed = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAnyAsUsed, receiveAgain(e), settleDay, putAwayAny, payExtraAny, same }
  }
  // 案3：締める時に、超えた記録を捨てる。
  action settleDroppingExcess = {
    nondet chosen = arrived.powerset().filter(s => s.size() == (if (arrived.size() < issued) arrived.size() else issued)).oneOf()
    all {
      not(open), not(closed), closed' = true, keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, checking' = Set(), counted' = counted, notCounted' = notCounted,
    }
  }
  action stepDropExcess = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleDroppingExcess, putAwayAny, payExtraAny, same }
  }
  // 案4：締めた後に届いて、残りの無い記録を捨てる。
  action receiveDroppingLate(e: Entry): bool = all {
    onTheWay.contains(e), onTheWay' = onTheWay.exclude(Set(e)), keepGates, closed' = closed, checking' = checking, counted' = counted,
    arrived' = if (closed) arrived else arrived.union(Set(e)),
    used' = if (closed and used.size() < issued) used.union(Set(e)) else used,
    notCounted' = notCounted,
  }
  action receiveAnyDroppingLate = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receiveDroppingLate(e) }
  action stepDropLate = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAnyDroppingLate, receiveAgain(e), settleDay, putAwayAny, payExtraAny, same }
  }
  // 案5：もう一度届いた記録を、新しい記録として受ける。
  action receiveAgainAsNew(e: Entry): bool = all {
    arrived.union(used).union(checking).union(counted).union(notCounted).contains(e), keepGates, onTheWay' = onTheWay, closed' = closed, checking' = checking, counted' = counted,
    arrived' = if (closed) arrived else arrived.union(Set(e)),
    used' = if (closed and used.size() < issued) used.union(Set(e)) else used,
    notCounted' = if (closed and used.size() >= issued) notCounted.union(Set(e)) else notCounted,
  }
  action stepAgainAsNew = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgainAsNew(e), settleDay, putAwayAny, payExtraAny, same }
  }
  // 案6：締める時に、二度目からの入場を、すべて超えたとみなす。
  action settleOnlyFirst = {
    nondet chosen = arrived.powerset().filter(s => s.size() == (if (arrived == Set()) 0 else 1)).oneOf()
    all {
      not(open), not(closed), closed' = true, keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, checking' = arrived.exclude(chosen), counted' = counted, notCounted' = notCounted,
    }
  }
  action stepSecondIsExcess = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleOnlyFirst, putAwayAny, payExtraAny, same }
  }
  // 案7：閉場する前にも締める。
  action settleWhileOpen = {
    nondet chosen = arrived.powerset().filter(s => s.size() == (if (arrived.size() < issued) arrived.size() else issued)).oneOf()
    all {
      not(closed), closed' = true, keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, checking' = arrived.exclude(chosen), counted' = counted, notCounted' = notCounted,
    }
  }
  action stepSettleWhileOpen = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleWhileOpen, putAwayAny, payExtraAny, same }
  }

  // 案8：買い足した一回を、使い終えた回数に加える。
  action payAsUsedAny = all {
    checking != Set(),
    nondet e = checking.oneOf()
    all {
      checking' = checking.exclude(Set(e)), used' = used.union(Set(e)), counted' = counted, notCounted' = notCounted,
      keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed,
    },
  }
  action stepPaidAsUsed = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleDay, putAwayAny, payAsUsedAny, same }
  }
  // 案9：買い足した入場を、調べているから外すだけにする。
  action payForgottenAny = all {
    checking != Set(),
    nondet e = checking.oneOf()
    all {
      checking' = checking.exclude(Set(e)), used' = used, counted' = counted, notCounted' = notCounted,
      keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed,
    },
  }
  action stepPaidForgotten = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleDay, putAwayAny, payForgottenAny, same }
  }

  // 安全性
  val usedWithinIssued = used.size() <= issued
  // 保存。左は入口の側が、右は精算の側と届く途中が持つ。
  val everyEntryCounted =
    GATES.fold(0, (sum, g) => sum + admitted.get(g)) == used.size() + (onTheWay.size() + arrived.size()) + checking.size() + counted.size() + notCounted.size()

  // 疑い。残りのある権利の入場を、超えたとはしない。
  val excessOnlyWhenOver = checking != Set() implies used.size() == issued
}
