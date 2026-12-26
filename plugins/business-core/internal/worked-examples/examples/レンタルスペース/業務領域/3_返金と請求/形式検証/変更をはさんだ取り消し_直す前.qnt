// 変更をはさんで取り消すと、取消料を免れたり、覚えの無い取消料がかかったりしないか（直す前）。
// 決まりを一つずつ外した形で、違反が出ることを示す。確かめる決まりは「変更をはさんだ取り消し.qnt」と同じである。
//
//   quint verify "変更をはさんだ取り消し_直す前.qnt" --backend=tlc --step <形> --invariant <性質>
//     stepNoCarry    引き継がない                       → noEscape に違反
//     stepLastOnly   最後の変更の表の額だけを引き継ぐ   → noEscape に違反
//     stepAtReply    承認された日の率で引き継ぐ         → noSurprise に違反
//     stepHostToo    貸す人の申込みでも引き継ぐ         → noSurprise に違反
module carried_fee_before {
  type Change = { byGuest: bool, appliedAt: int, start: int, amount: int }

  // 始まりまでの日数から率を求める。取消料は「額 × 率」のまま、100で割らずに持つ。
  pure def rate(days: int): int = if (days >= 7) 0 else if (days >= 3) 30 else if (days >= 1) 50 else 100
  pure def bigger(a: int, b: int): int = if (a > b) a else b
  pure def smaller(a: int, b: int): int = if (a < b) a else b
  pure def feeOf(amount: int, days: int, carried: int): int = smaller(100 * amount, bigger(amount * rate(days), carried))
  pure val STARTS = Set(8, 16)       // 始まりの日
  pure val AMOUNTS = Set(2, 5)       // 利用料。5時間と2時間
  pure val LAST = 16
  pure val CHANGES = 3               // 探索のための上限。業務の上限ではない

  var today: int
  var start: int
  var amount: int
  var carried: int                   // 引き継いだ取消料
  var pending: List[Change]          // 返事を待っている変更。高々一件
  var fee: int                       // 取り消した時の取消料。-1 は、まだ取り消していない
  var count: int                     // 申し込んだ変更の数（探索の上限のためだけに持つ）
  var history: Set[int]              // 借りる人が申し込んで成立した変更ごとの、申し込んだ日の表だけで求めた取消料（検査のためだけに持つ）

  action init = all { today' = 0, start' = 8, amount' = 5, carried' = 0, pending' = [], fee' = -1, count' = 0, history' = Set() }
  action same = all { fee' = fee, count' = count }

  action nextDay = all {
    fee < 0, today + 1 < start, today' = today + 1,
    start' = start, amount' = amount, carried' = carried, pending' = pending, history' = history, same,
  }
  // 値だけを変えることも、日だけを変えることもある。
  action apply(byGuest: bool, s: int, a: int): bool = all {
    fee < 0, pending.length() == 0, count < CHANGES, s > today,
    pending' = [{ byGuest: byGuest, appliedAt: today, start: s, amount: a }], count' = count + 1,
    today' = today, start' = start, amount' = amount, carried' = carried, history' = history, fee' = fee,
  }
  action refuse = all {
    fee < 0, pending.length() == 1, pending' = [],
    today' = today, start' = start, amount' = amount, carried' = carried, history' = history, same,
  }
  // 引き継ぐ額の求め方を、引数で受け取る。
  action acceptWith(newCarried: Change => int): bool = all {
    fee < 0, pending.length() == 1,
    val c = pending[0]
    all {
      carried' = newCarried(c),
      history' = if (c.byGuest) history.union(Set(amount * rate(start - c.appliedAt))) else history,
      start' = c.start, amount' = c.amount,
    },
    pending' = [], today' = today, same,
  }
  action cancel = all {
    fee < 0, fee' = feeOf(amount, start - today, carried), pending' = [],
    today' = today, start' = start, amount' = amount, carried' = carried, history' = history, count' = count,
  }
  action stutter = all { today' = today, start' = start, amount' = amount, carried' = carried, pending' = pending, history' = history, same }

  // 借りる人が申し込んだ時に取り消していたら、の取消料。貸す人が申し込んだ変更では増やさない。
  def rightCarry(c: Change): int = if (c.byGuest) bigger(carried, feeOf(amount, start - c.appliedAt, carried)) else carried
  action stepWith(newCarried: Change => int): bool = {
    nondet g = Set(true, false).oneOf()
    nondet s = STARTS.oneOf()
    nondet a = AMOUNTS.oneOf()
    any { nextDay, apply(g, s, a), acceptWith(newCarried), refuse, cancel, stutter }
  }

  val worst = history.fold(0, (acc, x) => bigger(acc, x))
  // 借りる人は、変更をはさんでも、申し込んだ日に取り消すより安くできない。ただし、いまの負担額が上限である。
  val noEscape = fee >= 0 implies fee >= smaller(100 * amount, worst)
  // 取消料は、いまの表の額か、借りる人が申し込んだ日の表の額で説明できる。返事の遅れや、貸す人の申込みでは上がらない。
  val noSurprise = fee >= 0 implies fee <= smaller(100 * amount, bigger(amount * rate(start - today), worst))

  action stepNoCarry = stepWith(c => 0)
  action stepLastOnly = stepWith(c => if (c.byGuest) amount * rate(start - c.appliedAt) else carried)
  action stepAtReply = stepWith(c => if (c.byGuest) bigger(carried, feeOf(amount, start - today, carried)) else carried)
  action stepHostToo = stepWith(c => bigger(carried, feeOf(amount, start - c.appliedAt, carried)))
  action step = stepNoCarry
}
