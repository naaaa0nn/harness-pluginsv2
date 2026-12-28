// 申告の記録と年の経費で、決まりの条件を一つずつ外したもの。注記は、破れる性質である。
module filing_and_cancel_before {
  import filing_and_cancel.* from "./申告の記録と取消しの前後"

  action stepByOther = plan("byOther")               // O1 ①　onlyByBoss
  action stepOpenYear = plan("openYear")             // O1 ②　yearIsOver
  action stepAnyClaim = plan("anyClaim")             // O1 ③　itemsBelong
  action stepOnlyCurrent = plan("onlyCurrent")       // O1 ③　今の年の経費に入っている立替しか、内訳に入れさせない。refusedOnlyWhenUnmet
  action stepAnyTotal = plan("anyTotal")             // O1 ④　totalIsSum、gapExplained
  action stepRefuseEmpty = plan("refuseEmpty")       // O1 ④　内訳の無い申告を断る。refusedOnlyWhenUnmet
  action stepAsRead = plan("asRead")                 // O1 ⑤　先に読んだ答えで記録を残す。oneFiling
  action stepRecordNow = plan("recordNow")           // 申告に使った内訳ではなく、記録する時の内訳を残す。filedAsSent

  // 操作は変えず、計算の決まりだけを変える。破れるのは、同じ行の性質である。
  action stepAsAgreed = plan("")
  val countedAfterClosing = countedOnce("closeYear")     // 年末で締め切り、遅れて認めた分を数えない
  val countedByApproval = countedOnce("byApproval")      // 認めた日の年に数える
  val changeShownUnlessZero = changeShown("hideZero")    // 差の額が0円なら、変わった立替を見せない

  action stepRefuseAgain = plan("refuseAgain")           // 二度目の同じ依頼を、断ったと答える。sameRequestAnswered
  action stepSameForAnyItems = plan("sameForAnyItems")   // 合計や内訳が違う申告も、同じ依頼とみなす。alreadyOnlyWhenTrue
}
