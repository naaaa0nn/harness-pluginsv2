// 振込の記録と取消しの前後.qnt の決まりを、一つずつ外す。w が外した決まりの名前で、asAgreed は何も外さない。
// 状態と性質の意味は 振込の記録と取消しの前後.qnt と同じである。結果は検証の記録.md にある。
module transfer_and_cancel_before {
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
  action begin(w: str, i: int): bool = all {
    paidAt.get(i) != NONE, not(i.in(waiting)), not(i.in(rows)), if (w == "ignoreCancel") rows == Set() else mayRecord(i), waiting' = waiting.union(Set(i)),
    clock' = clock, cancelledAt' = cancelledAt, paidAt' = paidAt, rows' = rows, dropped' = dropped,
  }
  // 確定する時の記録と取消しで、判定し直す。
  action record(w: str, i: int): bool = {
    val ok = if (w == "recordTwice") inTime(i) else if (w.in(Set("cancelAsRead", "ignoreCancel"))) rows == Set()
      else if (w == "refuseCancelled") rows == Set() and cancelledAt == NONE
      else if (w == "refuseSameTime") rows == Set() and (cancelledAt == NONE or paidAt.get(i) < cancelledAt) else mayRecord(i)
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
  action plan(w: str): bool = {
    nondet i = IDS.oneOf()
    any { pay(i), begin(w, i), record(w, i), cancel, timePasses, stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")                // 決まりを外さない。どの性質も通る
  action stepRecordTwice = plan("recordTwice")          // 確定する時に、振込の記録が無いかを確かめ直さない
  action stepCancelAsRead = plan("cancelAsRead")        // 確定する時に、取消しの有無と時刻を確かめ直さない
  action stepIgnoreCancel = plan("ignoreCancel")        // 取消しの有無も時刻も、一度も確かめない
  action stepRefuseCancelled = plan("refuseCancelled")  // 取り消した立替には、いつの振込も記録しない
  action stepRefuseSameTime = plan("refuseSameTime")    // 取消しと同じ時刻の振込を記録しない

  val onceOnly = rows.size() <= 1
  val noneAfterCancel = rows.forall(i => cancelledAt == NONE or paidAt.get(i) <= cancelledAt)
  val nothingDropped = not(dropped)
}
