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
    clock' = clock, receipt' = "doing", acceptedAt' = clock, refundRows' = refundRows, notices' = notices, refund' = refund, answerWrong' = answerWrong,
    keepClosing,
  }
  action commitLater = all {
    receipt == "doing",
    clock' = clock, receipt' = "done", acceptedAt' = acceptedAt,
    refundRows' = refundRows + 1, notices' = if (acceptedAt >= cutoff(0)) notices + 1 else notices, refund' = FEE, answerWrong' = answerWrong,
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
  // 締めの処理が終わったかどうかで、知らせるかを決める。
  // 破れる性質：safe のうち noticeOnce
  action stepNoticeByClosed = any { tick, receiveWith(true, statements.get(0) > 0, false, FEE, receiveAnswer), idle, closings }
  // 同じ結果がもう一度届いた時にも、締めの時刻を過ぎていれば知らせの行を残す。
  // 破れる性質：safe のうち noticeOnce
  action stepNoticeAgain = any { tick, receiveWith(true, clock >= cutoff(0), clock >= cutoff(0), FEE, receiveAnswer), idle, closings }
  // 締めた後に受け付けたら、貸す人から引ける手取りの分だけを返す。
  // 破れる性質：safe のうち fullRefund
  action stepRefundNet = any {
    tick, receiveWith(true, clock >= cutoff(0), false, if (paidForSale > 0) paidForSale else FEE, receiveAnswer), idle, closings,
  }
  // もう一度届いた結果にも、初めてと同じく、受け付けたと答える。
  // 破れる性質：safe のうち rightAnswer
  action stepAnswerAccepted = any { tick, receiveWith(true, clock >= cutoff(0), false, FEE, "accepted"), idle, closings }
  // 利用時間が締めの時刻ちょうどに終わった予約を、締める月に入れない。
  // 破れる性質：safe のうち saleInMonth
  action stepSkipMidnight = any {
    tick, receive(true), idle, choose(1, true), choose(2, true),
    closeWith(1, true, true, true, false), closeWith(2, true, true, true, false),
  }
}
