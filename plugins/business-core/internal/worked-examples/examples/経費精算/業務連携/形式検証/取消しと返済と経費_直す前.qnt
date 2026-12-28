// 立替の取消しで、決まりを一つずつ外したもの。注記は、破れる性質である。
module cancel_across_before {
  import cancel_across.* from "./取消しと返済と経費"

  action stepRepayLate = plan("repayLate")             // 返済だけが、遅れて取消しを使い始める。nothingLeft
  action stepYearLate = plan("yearLate")               // 年ごとの経費だけが、遅れて取消しを使い始める。nothingLeft
  action stepAnyTransfer = plan("anyTransfer")         // O2 ①　取り消した後の振込も記録する。laterIsRefused
  action stepRefuseTransfer = plan("refuseTransfer")   // O2 ①　取り消した立替には、いつの振込も記録しない。backAsPaid
  action stepRefuseFiling = plan("refuseFiling")       // O3　取り消した立替を含む申告の記録を断る。earlierIsAccepted
  action stepRecordNow = plan("recordNow")             // O3　申告に使った額ではなく、記録する時の額を残す。gapAsUsed
}
