// 設計の条件を一つずつ外したモデル。どれも、壊れる順序が見つかるはずである。
module CloseAndRefundBefore {
  import CloseAndRefund.* from "./締めと全額返金"

  action closings = any { choose(1, true), choose(2, true), close(1, true, true, true), close(2, true, true, true) }

  // 締めの処理が動いた時に残っている受付を、すべて使う。
  // 破れる性質：safe のうち saleFollowsCutoff
  action stepLatestState = any {
    tick, receive(true), idle,
    choose(1, true), choose(2, true), close(1, false, true, true), close(2, false, true, true),
  }
  // ロックの前に時刻を読む受付。読んだ時刻と、確定した時刻がずれる。
  action readClockFirst = all {
    receipt == "none",
    clock' = clock, receipt' = "doing", acceptedAt' = clock, refundRows' = refundRows,
    keepClosing,
  }
  action commitLater = all {
    receipt == "doing",
    clock' = clock, receipt' = "done", acceptedAt' = acceptedAt,
    refundRows' = refundRows + 1,
    keepClosing,
  }
  // 破れる性質：safe のうち saleFollowsCutoff
  action stepClockBeforeLock = any { tick, readClockFirst, commitLater, idle, closings }
  // 同じ月の明細がもうあるかを、確かめない。
  // 破れる性質：safe のうち oneStatement
  action stepCloseAgain = any {
    tick, receive(true), idle,
    choose(1, true), choose(2, true), close(1, true, false, true), close(2, true, false, true),
  }
  // 前の月を締め終えたかを見ずに、締める月を選ぶ。
  // 破れる性質：safe のうち deductionFollowsCutoff
  action stepAnyOrder = any {
    tick, receive(true), idle,
    choose(1, false), choose(2, false), close(1, true, true, true), close(2, true, true, true),
  }
  // 引ききれなかった額を、次の月に引かない。
  // 破れる性質：safe のうち deductionFollowsCutoff
  action stepForgetRest = any {
    tick, receive(true), idle,
    choose(1, true), choose(2, true), close(1, true, true, false), close(2, true, true, false),
  }
  // 同じ結果がもう一度届くと、もう一度受け付ける。
  // 破れる性質：safe のうち refundOnce
  action stepReceiveAgain = any { tick, receive(false), idle, closings }
}
