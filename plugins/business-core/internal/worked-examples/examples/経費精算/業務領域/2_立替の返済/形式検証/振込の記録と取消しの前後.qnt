// 振込の記録どうしが重なるとき、振込の記録と取消しが前後するときに、振込を一回だけ、正しく残せるか。
// 決まり：立替の返済の業務知識の「振込を記録できる条件」、立替の返済の永続化の「操作が重なったとき」。
//
//   onceOnly        振込の記録は、一件の立替に一つまでである
//   noneAfterCancel 取り消した後に行った振込は、記録に残らない
//   nothingDropped  まだ記録が無く、取消し以前に行った振込の記録を断らない
//
// 承認された立替が一件ある。振込は二回まで行われうるとし、一回ずつ記録する。
// 時刻は0から2までとする。同じ時刻に振込と取消しがある場合も含む。
module transfer_and_cancel {
  pure val IDS: Set[int] = Set(1, 2)
  pure val NONE: int = -1
  var clock: int
  var cancelledAt: int             // 取消しの時刻。無ければ NONE
  var paidAt: int -> int           // 実際に振り込んだ時刻。無ければ NONE
  var waiting: Set[int]            // 記録できると読み、確定を待つ振込
  var rows: Set[int]               // 残った振込の記録
  var dropped: bool                // 記録すべき振込を断った（検査のためだけに持つ）

  action init = all {
    clock' = 0, cancelledAt' = NONE, paidAt' = IDS.mapBy(_ => NONE), waiting' = Set(), rows' = Set(), dropped' = false,
  }
  // 取消し以前に行った振込か。同じ時刻を含む。
  def inTime(i: int): bool = cancelledAt == NONE or paidAt.get(i) <= cancelledAt
  def mayRecord(i: int): bool = rows == Set() and inTime(i)

  // 事業主が実際に振り込む。取り消した後に誤って振り込むこともある。
  action pay(i: int): bool = all {
    paidAt.get(i) == NONE, paidAt' = paidAt.set(i, clock),
    clock' = clock, cancelledAt' = cancelledAt, waiting' = waiting, rows' = rows, dropped' = dropped,
  }
  // 事業主が記録を始め、記録できるかを読む。
  action begin(i: int): bool = all {
    paidAt.get(i) != NONE, not(i.in(waiting)), not(i.in(rows)), mayRecord(i), waiting' = waiting.union(Set(i)),
    clock' = clock, cancelledAt' = cancelledAt, paidAt' = paidAt, rows' = rows, dropped' = dropped,
  }
  // 確定する時の記録と取消しで、判定し直す。
  action record(i: int): bool = {
    val ok = mayRecord(i)
    all {
      i.in(waiting), waiting' = waiting.exclude(Set(i)),
      rows' = if (ok) rows.union(Set(i)) else rows,
      dropped' = (dropped or (not(ok) and mayRecord(i))),
      clock' = clock, cancelledAt' = cancelledAt, paidAt' = paidAt,
    }
  }
  action cancel = all {
    cancelledAt == NONE, cancelledAt' = clock,
    clock' = clock, paidAt' = paidAt, waiting' = waiting, rows' = rows, dropped' = dropped,
  }
  action timePasses = all {
    clock < 2, clock' = clock + 1,
    cancelledAt' = cancelledAt, paidAt' = paidAt, waiting' = waiting, rows' = rows, dropped' = dropped,
  }
  action stutter = all { clock' = clock, cancelledAt' = cancelledAt, paidAt' = paidAt, waiting' = waiting, rows' = rows, dropped' = dropped }
  action step = {
    nondet i = IDS.oneOf()
    any { pay(i), begin(i), record(i), cancel, timePasses, stutter }
  }

  val onceOnly = rows.size() <= 1
  val noneAfterCancel = rows.forall(i => cancelledAt == NONE or paidAt.get(i) <= cancelledAt)
  val nothingDropped = not(dropped)

  // 振り込んで記録する。
  run paidTest = init.then(pay(1)).then(begin(1)).then(record(1)).expect(rows == Set(1))
  // 二つの記録が、どちらも記録は無いと読む。一つだけ残る。
  run bothRecordTest = init.then(pay(1)).then(pay(2)).then(begin(1)).then(begin(2)).then(record(1)).then(record(2)).expect(rows == Set(1))
  // 振り込み、取り消し、その後で振込を記録する。
  run recordAfterCancelTest = init.then(pay(1)).then(timePasses).then(cancel).then(begin(1)).then(record(1)).expect(rows == Set(1) and cancelledAt == 1)
  // 振込と取消しが同じ時刻でも、記録と取消しのどちらが先かによらず、記録が残る。
  run sameTimeRecordFirstTest = init.then(pay(1)).then(begin(1)).then(record(1)).then(cancel).expect(rows == Set(1) and cancelledAt == 0)
  run sameTimeCancelFirstTest = init.then(pay(1)).then(begin(1)).then(cancel).then(record(1)).expect(rows == Set(1) and cancelledAt == 0)
  // 取り消した後に振り込んだ。記録を始められない。
  run paidAfterCancelTest = init.then(cancel).then(timePasses).then(pay(1)).then(begin(1)).fail()
}
