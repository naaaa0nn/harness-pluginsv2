// 振込の記録で、決まりの条件を一つずつ外したもの。注記は、破れる性質である。
module transfer_and_cancel_before {
  import transfer_and_cancel.* from "./振込の記録と取消しの前後"

  action stepByOther = plan("byOther")                   // O1 ①　onlyByBoss
  action stepNotApproved = plan("notApproved")           // O1 ②　approvedFirst
  action stepAsRead = plan("asRead")                     // O1 ③　先に読んだ答えで記録を残す。onlyOnce
  action stepPart = plan("part")                         // O1 ④　fullAmount
  action stepFuture = plan("future")                     // O1 ⑤　notFuture
  action stepAnyTransfer = plan("anyTransfer")           // O1 ⑥　beforeCancel
  action stepCancelAsRead = plan("cancelAsRead")         // O1 ⑥　取り消されたかを、先に読んだ答えで決める。beforeCancel
  action stepRefuseCancelled = plan("refuseCancelled")   // O1 ⑥　取り消した立替の振込を、いつの分でも断る。refusedOnlyWhenUnmet
  action stepRefuseLate = plan("refuseLate")             // 返済期限を過ぎた振込を断る。refusedOnlyWhenUnmet
  action stepRefuseEarly = plan("refuseEarly")           // 承認する前の振込を、承認した後でも断る。refusedOnlyWhenUnmet
  action stepEraseOnCancel = plan("eraseOnCancel")       // 取り消したら、振込の記録も消す。recordStays
  action stepDropOverdue = plan("dropOverdue")           // 返済期限を過ぎたら、未返済額を無くす。owedStays
  action stepBeforePaid = plan("beforePaid")             // O1 ⑦　afterPaid
  action stepRefuseSameDay = plan("refuseSameDay")       // O1 ⑦　支払日と同じ日の振込も断る。refusedOnlyWhenUnmet
  action stepRefuseAgain = plan("refuseAgain")           // 二度目の同じ依頼を、断ったと答える。sameRequestAnswered
  action stepSameForAnyTime = plan("sameForAnyTime")     // 別の時刻の振込も、同じ依頼とみなす。alreadyOnlyWhenTrue
}
