// 取消しの日時.qnt の決まりを、一つずつ外す。結果は検証の記録.md にある。
module cancel_time_before {
  import cancel_time.* from "./取消しの日時"

  // 取消しの日時に、ロックを待つ前の時刻を使う。
  // 破れる性質：beforeCancel
  action stepTimeBeforeLock = plan("timeBeforeLock")

  // まだ来ていない日時の振込も記録する。
  // 破れる性質：beforeCancel
  action stepFuture = plan("future")

  // 取り消した立替でも、振り込んだ日時を取消しの日時と比べない。
  // 破れる性質：beforeCancel
  action stepAnyTransfer = plan("anyTransfer")

  // 取り消した立替の振込は、すべて断る。
  // 破れる性質：earlierAccepted
  action stepRefuseCancelled = plan("refuseCancelled")
}
