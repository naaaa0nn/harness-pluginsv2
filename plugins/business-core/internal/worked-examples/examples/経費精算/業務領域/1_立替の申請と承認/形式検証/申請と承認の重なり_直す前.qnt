// 申請と承認で、決まりの条件を一つずつ外したもの。注記は、破れる性質である。
module claim_overlap_before {
  import claim_overlap.* from "./申請と承認の重なり"

  action stepSubmitBadBody = plan("submitBadBody")         // O1 ①　bodyIsValid
  action stepSubmitAsRead = plan("submitAsRead")           // O1 ②　先に読んだ答えで申請を受ける。oneLive
  action stepIgnoreDenied = plan("ignoreDenied")           // O1 ②　否認された立替を数えない。oneLive
  action stepCountCancelled = plan("countCancelled")       // O1 ②　取り消した立替も数える。refusedOnlyWhenUnmet
  action stepSaveByOther = plan("saveByOther")             // O2 ①　onlyByRightPerson
  action stepSaveAsRead = plan("saveAsRead")               // O2 ②　approvedAsSeen
  action stepSaveBadBody = plan("saveBadBody")             // O2 ③　bodyIsValid
  action stepSaveOtherReceipt = plan("saveOtherReceipt")   // O2 ④　oneLive
  action stepApproveByOther = plan("approveByOther")       // O3 ①　onlyByRightPerson
  action stepApproveAnyState = plan("approveAnyState")     // O3 ②　recordsStay
  action stepApproveUnseen = plan("approveUnseen")         // O3 ③　approvedAsSeen
  action stepApprovePart = plan("approvePart")             // O3 ④　approvedInFull
  action stepDenyByOther = plan("denyByOther")             // O4 ①　onlyByRightPerson
  action stepDenyAnyState = plan("denyAnyState")           // O4 ②　recordsStay
  action stepDenyUnseen = plan("denyUnseen")               // O4 ③　deniedAsSeen
  action stepDenyNoReason = plan("denyNoReason")           // O4 ④　reasonGiven
  action stepCancelByOther = plan("cancelByOther")         // O5 ①　onlyByRightPerson
  action stepCancelAnyState = plan("cancelAnyState")       // O5 ②　cancelledWasApproved
  action stepCancelNoReason = plan("cancelNoReason")       // O5 ③　reasonGiven

  action stepRefuseAgain = plan("refuseAgain")             // 二度目の同じ依頼を、断ったと答える。sameRequestAnswered
  action stepSameForAnyone = plan("sameForAnyone")         // ほかの従業員の申請も、同じ依頼とみなす。alreadyOnlyWhenTrue
  action stepSameForAnyBody = plan("sameForAnyBody")       // 内容が違う申請も、同じ依頼とみなす。alreadyOnlyWhenTrue
  action stepCancelAgain = plan("cancelAgain")             // 二度目の取消しで、理由を書き換える。recordsStay
}
