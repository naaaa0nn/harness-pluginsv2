// 変更をはさんで取り消すと、取消料を免れたり、覚えの無い取消料がかかったりしないか。
// 確かめる決まりと、性質の名前：
//   負担額と売上の業務知識「引き継いだ取消料」「取消料」、BDD-REFUND-AND-CHARGE-004、BDD-REFUND-AND-CHARGE-006、BDD-REFUND-AND-CHARGE-008  noEscape
//   負担額と売上の業務知識「引き継いだ取消料」、BDD-REFUND-AND-CHARGE-005                      noSurprise
//
// 捨てたもの：時刻の分、サービス料、部屋の空き。一日を一歩とし、利用料は5時間分と2時間分の二つにした。
//
//   quint verify "変更をはさんだ取り消し.qnt" --backend=tlc --invariants noEscape noSurprise
//   quint test "変更をはさんだ取り消し.qnt"
module carried_fee {
  type Change = { byGuest: bool, appliedAt: int, start: int, amount: int }

  // 始まりまでの日数から率を求める。取消料は「額 × 率」のまま、100で割らずに持つ。
  pure def rate(days: int): int = if (days >= 7) 0 else if (days >= 3) 30 else if (days >= 1) 50 else 100
  pure def bigger(a: int, b: int): int = if (a > b) a else b
  pure def smaller(a: int, b: int): int = if (a < b) a else b
  // 取消料は、いまの負担額を超えない。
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
  action refuseWith(newCarried: Change => int): bool = all {
    fee < 0, pending.length() == 1, pending' = [],
    today' = today, start' = start, amount' = amount, carried' = newCarried(pending[0]), history' = history, same,
  }
  // 断られた変更で引き継ぐ額と、引き継ぐ額の求め方を、引数で受け取る。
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
  action refuse = refuseWith(c => carried)
  action cancel = cancelWith(feeOf(amount, start - today, carried))
  action cancelWith(charged: int): bool = all {
    fee < 0, fee' = charged, pending' = [],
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

  action step = stepWith(rightCarry)

  // 前件に届く例
  action accept = acceptWith(rightCarry)
  action wait7 = nextDay.then(nextDay).then(nextDay).then(nextDay).then(nextDay).then(nextDay).then(nextDay)

  // BDD-REFUND-AND-CHARGE-004：前の日に先へ移し、翌日に取り消す。
  run moveThenCancelTest = init.then(wait7).then(apply(true, 16, 5)).then(accept).then(cancel).expect(fee == 250 and noEscape)
  // BDD-REFUND-AND-CHARGE-006：二度移しても、一度目に引き継いだ分が残る。
  run moveTwiceTest = init.then(wait7).then(apply(true, 16, 5)).then(accept).then(apply(true, 16, 5)).then(accept).then(cancel).expect(fee == 250)
  // BDD-REFUND-AND-CHARGE-005：貸す人が移したなら、かからない。
  run hostMoveTest = init.then(wait7).then(apply(false, 16, 5)).then(accept).then(cancel).expect(fee == 0)
  // BDD-REFUND-AND-CHARGE-008：縮めた後の負担額を超えない。
  run shortenTest = init.then(wait7).then(apply(true, 16, 2)).then(accept).then(cancel).expect(fee == 200)
  // 無料の間に申し込んだ変更は、返事が遅れても、取消料を引き継がない。
  run slowReplyTest = init.then(apply(true, 16, 5)).then(wait7).then(accept).then(cancel).expect(fee == 0)
  // 断られた変更は、元の予約の取消料を変えない。
  run refusedTest = init.then(apply(true, 16, 5)).then(refuse).then(cancel).expect(fee == 0)
}
