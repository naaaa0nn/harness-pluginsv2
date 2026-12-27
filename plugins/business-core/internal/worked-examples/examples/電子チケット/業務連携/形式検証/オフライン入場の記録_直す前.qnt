// オフライン入場の記録.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module offline_admission_before {
  type Entry = (str, int)   // 入口の名前と、通し番号
  pure val GATES: Set[str] = Set("down", "up", "third")   // 川下口、川上口と、催しが増やした三つめ
  pure val ENTRIES: Set[Entry] = tuples(GATES, Set(1, 2))

  var issued: int             // 発行した回数。オフライン入場の権利は一日だけに使えるので、朝の名簿の残りも、これと同じである
  // 入口の側
  var open: bool
  var admitted: str -> int    // 入口ごとに、入れた回数
  // 届く途中と、精算の側
  var onTheWay: Set[Entry]
  var arrived: Set[Entry]     // 届いたが、まだ締めていない
  var closed: bool
  var whole: bool             // 締めた時に、すべての記録がそろっていた
  var used: Set[Entry]
  var checking: Set[Entry]
  var holder: Set[Entry]     // 持ち主が負うと決めた
  var organizer: Set[Entry]   // 主催者が負うと決めた

  action init = {
    nondet n = Set(1, 2).oneOf()
    initWith(n)
  }
  action initWith(n: int): bool = all {
    issued' = n, open' = true, admitted' = GATES.mapBy(_ => 0), closed' = false, whole' = false,
    onTheWay' = Set(), arrived' = Set(), used' = Set(), checking' = Set(), holder' = Set(), organizer' = Set(),
  }
  action keepGates = all { issued' = issued, open' = open, admitted' = admitted }

  // 入口の側。名簿の残りと、この入口が入れた回数だけを見る。
  action admit(g: str): bool = all {
    open, admitted.get(g) < issued,
    admitted' = admitted.setBy(g, n => n + 1),
    onTheWay' = onTheWay.union(Set((g, admitted.get(g) + 1))),
    issued' = issued, open' = open, arrived' = arrived, closed' = closed, whole' = whole, used' = used, checking' = checking, holder' = holder, organizer' = organizer,
  }
  action closeGates = all {
    open, open' = false, issued' = issued, admitted' = admitted,
    onTheWay' = onTheWay, arrived' = arrived, closed' = closed, whole' = whole, used' = used, checking' = checking, holder' = holder, organizer' = organizer,
  }

  // 精算の側。締めるまでは、届いた記録を置くだけである。期限に締めた後に届けば、残りがあれば使い終え、無ければ主催者が負う。
  action receive(e: Entry): bool = all {
    onTheWay.contains(e), onTheWay' = onTheWay.exclude(Set(e)), keepGates, closed' = closed, whole' = whole, checking' = checking, holder' = holder,
    arrived' = if (closed) arrived else arrived.union(Set(e)),
    used' = if (closed and used.size() < issued) used.union(Set(e)) else used,
    organizer' = if (closed and used.size() >= issued) organizer.union(Set(e)) else organizer,
  }
  // 同じ入口の同じ番号が、もう一度届く。何も変えない。
  action receiveAgain(e: Entry): bool = all {
    arrived.union(used).union(checking).union(holder).union(organizer).contains(e), same,
  }
  // 閉場の後に締める。発行した回数までを使い終えたとし、残りを調べる。
  // 記録がそろわないまま期限になって締めたら、残りは調べずに、主催者が負う。
  action settleDay = {
    nondet chosen = arrived.powerset().filter(s => s.size() == (if (arrived.size() < issued) arrived.size() else issued)).oneOf()
    val over = arrived.exclude(chosen)
    all {
      not(open), not(closed), closed' = true, whole' = (onTheWay == Set()), keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, holder' = holder,
      checking' = if (onTheWay == Set()) over else Set(),
      organizer' = if (onTheWay == Set()) organizer else organizer.union(over),
    }
  }
  action putAway(e: Entry): bool = all {
    checking.contains(e), checking' = checking.exclude(Set(e)), holder' = holder, organizer' = organizer.union(Set(e)),
    keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, whole' = whole, used' = used,
  }
  // 持ち主が一回分を負う。発行した回数にも、使い終えた回数にも加えない。
  action chargeHolder(e: Entry): bool = all {
    checking.contains(e), checking' = checking.exclude(Set(e)), holder' = holder.union(Set(e)), organizer' = organizer,
    keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, whole' = whole, used' = used,
  }
  action same = all {
    keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, whole' = whole, used' = used, checking' = checking, holder' = holder, organizer' = organizer,
  }

  action receiveAny = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receive(e) }
  action chargeHolderAny = all { checking != Set(), nondet e = checking.oneOf() chargeHolder(e) }
  action putAwayAny = all { checking != Set(), nondet e = checking.oneOf() putAway(e) }
  // 今の決まりのまま。
  action stepAsAgreed = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleDay, putAwayAny, chargeHolderAny, same }
  }

  action step = stepAsAgreed

  // 締める時に、届いた記録を、すべて使い終えたとする。
  action settleAll = {
    nondet chosen = arrived.powerset().filter(s => s == arrived).oneOf()
    all {
      not(open), not(closed), closed' = true, whole' = (onTheWay == Set()), keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, checking' = arrived.exclude(chosen), holder' = holder, organizer' = organizer,
    }
  }
  action stepSettleAll = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleAll, putAwayAny, chargeHolderAny, same }
  }
  // 締めた後に届いた記録を、残りを見ずに使い終えたとする。
  action receiveAsUsed(e: Entry): bool = all {
    onTheWay.contains(e), onTheWay' = onTheWay.exclude(Set(e)), keepGates, closed' = closed, whole' = whole, checking' = checking, holder' = holder,
    arrived' = if (closed) arrived else arrived.union(Set(e)),
    used' = if (closed) used.union(Set(e)) else used,
    organizer' = organizer,
  }
  action receiveAnyAsUsed = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receiveAsUsed(e) }
  action stepLateAsUsed = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAnyAsUsed, receiveAgain(e), settleDay, putAwayAny, chargeHolderAny, same }
  }
  // 締める時に、超えた記録を捨てる。
  action settleDroppingExcess = {
    nondet chosen = arrived.powerset().filter(s => s.size() == (if (arrived.size() < issued) arrived.size() else issued)).oneOf()
    all {
      not(open), not(closed), closed' = true, whole' = (onTheWay == Set()), keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, checking' = Set(), holder' = holder, organizer' = organizer,
    }
  }
  action stepDropExcess = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleDroppingExcess, putAwayAny, chargeHolderAny, same }
  }
  // 締めた後に届いて、残りの無い記録を捨てる。
  action receiveDroppingLate(e: Entry): bool = all {
    onTheWay.contains(e), onTheWay' = onTheWay.exclude(Set(e)), keepGates, closed' = closed, whole' = whole, checking' = checking, holder' = holder,
    arrived' = if (closed) arrived else arrived.union(Set(e)),
    used' = if (closed and used.size() < issued) used.union(Set(e)) else used,
    organizer' = organizer,
  }
  action receiveAnyDroppingLate = all { onTheWay != Set(), nondet e = onTheWay.oneOf() receiveDroppingLate(e) }
  action stepDropLate = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAnyDroppingLate, receiveAgain(e), settleDay, putAwayAny, chargeHolderAny, same }
  }
  // もう一度届いた記録を、新しい記録として受ける。
  action receiveAgainAsNew(e: Entry): bool = all {
    arrived.union(used).union(checking).union(holder).union(organizer).contains(e), keepGates, onTheWay' = onTheWay, closed' = closed, whole' = whole, checking' = checking, holder' = holder,
    arrived' = if (closed) arrived else arrived.union(Set(e)),
    used' = if (closed and used.size() < issued) used.union(Set(e)) else used,
    organizer' = if (closed and used.size() >= issued) organizer.union(Set(e)) else organizer,
  }
  action stepAgainAsNew = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgainAsNew(e), settleDay, putAwayAny, chargeHolderAny, same }
  }
  // 締める時に、二度目からの入場を、すべて超えたとみなす。
  action settleOnlyFirst = {
    nondet chosen = arrived.powerset().filter(s => s.size() == (if (arrived == Set()) 0 else 1)).oneOf()
    val over = arrived.exclude(chosen)
    all {
      not(open), not(closed), closed' = true, whole' = (onTheWay == Set()), keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, holder' = holder,
      checking' = if (onTheWay == Set()) over else Set(),
      organizer' = if (onTheWay == Set()) organizer else organizer.union(over),
    }
  }
  action stepSecondIsExcess = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleOnlyFirst, putAwayAny, chargeHolderAny, same }
  }
  // 閉場する前にも締める。
  action settleWhileOpen = {
    nondet chosen = arrived.powerset().filter(s => s.size() == (if (arrived.size() < issued) arrived.size() else issued)).oneOf()
    val over = arrived.exclude(chosen)
    all {
      not(closed), closed' = true, whole' = (onTheWay == Set()), keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, holder' = holder,
      checking' = if (onTheWay == Set()) over else Set(),
      organizer' = if (onTheWay == Set()) organizer else organizer.union(over),
    }
  }
  action stepSettleWhileOpen = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleWhileOpen, putAwayAny, chargeHolderAny, same }
  }

  // 持ち主が負う一回を、使い終えた回数に加える。
  action chargeAsUsedAny = all {
    checking != Set(),
    nondet e = checking.oneOf()
    all {
      checking' = checking.exclude(Set(e)), used' = used.union(Set(e)), holder' = holder, organizer' = organizer,
      keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, whole' = whole,
    },
  }
  action stepChargedAsUsed = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleDay, putAwayAny, chargeAsUsedAny, same }
  }
  // 持ち主が負うと決めた入場を、調べているから外すだけにする。
  action chargeForgottenAny = all {
    checking != Set(),
    nondet e = checking.oneOf()
    all {
      checking' = checking.exclude(Set(e)), used' = used, holder' = holder, organizer' = organizer,
      keepGates, onTheWay' = onTheWay, arrived' = arrived, closed' = closed, whole' = whole,
    },
  }
  action stepChargedForgotten = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleDay, putAwayAny, chargeForgottenAny, same }
  }

  // 記録がそろわないまま締めても、超えた入場を調べ、持ち主に負わせる。
  action settleWithoutAll = {
    nondet chosen = arrived.powerset().filter(s => s.size() == (if (arrived.size() < issued) arrived.size() else issued)).oneOf()
    all {
      not(open), not(closed), closed' = true, whole' = (onTheWay == Set()), keepGates, onTheWay' = onTheWay,
      arrived' = Set(), used' = chosen, checking' = arrived.exclude(chosen), holder' = holder, organizer' = organizer,
    }
  }
  action stepChargeWithoutAll = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveAny, receiveAgain(e), settleWithoutAll, putAwayAny, chargeHolderAny, same }
  }

  // 締めた後に届いた記録を、残りがあっても、すべて主催者が負うとする。
  action receiveLateAsOrganizer = all {
    onTheWay != Set(),
    nondet e = onTheWay.oneOf()
    all {
      onTheWay' = onTheWay.exclude(Set(e)), keepGates, closed' = closed, whole' = whole, checking' = checking, holder' = holder, used' = used,
      arrived' = if (closed) arrived else arrived.union(Set(e)),
      organizer' = if (closed) organizer.union(Set(e)) else organizer,
    },
  }
  action stepLateIgnoresUsesLeft = {
    nondet g = GATES.oneOf()
    nondet e = ENTRIES.oneOf()
    any { admit(g), closeGates, receiveLateAsOrganizer, receiveAgain(e), settleDay, putAwayAny, chargeHolderAny, same }
  }

  // 安全性
  val usedWithinIssued = used.size() <= issued
  // 保存。左は入口の側が、右は精算の側と届く途中が持つ。
  val everyEntryCounted =
    GATES.fold(0, (sum, g) => sum + admitted.get(g)) == used.size() + (onTheWay.size() + arrived.size()) + checking.size() + holder.size() + organizer.size()

  // 疑い。残りのある権利の入場を、超えたとはしない。
  val excessOnlyWhenOver = checking != Set() implies used.size() >= issued

  // 記録がそろわないまま締めた日の入場を、持ち主に負わせない。
  val chargedOnlyWithAllRecords = holder != Set() implies whole
  // 残りのある権利の入場を、主催者が負うことにしない。
  val organizerOnlyWhenOver = organizer != Set() implies used.size() >= issued
}
