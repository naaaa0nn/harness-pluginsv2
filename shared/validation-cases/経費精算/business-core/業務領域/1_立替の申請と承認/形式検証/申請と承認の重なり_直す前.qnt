// 申請と承認の重なりから、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module claim_overlap_before {
  import claim_overlap.* from "./申請と承認の重なり"

  // 立替の申請と承認の業務知識「申請の条件」：支払日、支払額、領収書、使い道がそろっている
  // 立替の申請と承認の業務知識「申請の条件」：支払日が、まだ来ていない日ではない
  // 立替の申請と承認の業務知識「申請の条件」：支払額が1円以上である
  // 支払日、支払額、使い道が申請できない内容でも、申請を受け付ける。
  // 破れる性質：bodyIsValid
  action stepSubmitBadBody = plan("submitBadBody")

  // 立替の申請と承認の業務知識「申請の条件」：支払日、支払額、領収書、使い道がそろっている
  // 領収書の無い申請を受け付ける。
  // 破れる性質：receiptGiven
  action stepSubmitNoReceipt = plan("submitNoReceipt")

  // 立替の申請と承認の永続化「操作の競合」：同じ領収書や同じ立替に二つの操作が同時に来たら、一つずつ順に確定する。後のほうは、先のほうの結果を見て、もう一度確かめる。
  // 立替の申請と承認の業務知識「申請の条件」：同じ領収書で、取り消していない立替が無い
  // 同じ領収書の立替があるかを、先に読んだ答えで決める。
  // 破れる性質：oneLive
  action stepSubmitAsRead = plan("submitAsRead")

  // 立替の申請と承認の業務知識「申請の条件」：否認された立替も、「取り消していない立替」に含まれる。
  // 否認された立替を数えない。
  // 破れる性質：oneLive
  action stepIgnoreDenied = plan("ignoreDenied")

  // 立替の申請と承認の業務知識「申請の条件」：同じ領収書で、取り消していない立替が無い
  // 取り消した立替も数える。
  // 破れる性質：refusedOnlyWhenUnmet
  action stepCountCancelled = plan("countCancelled")

  // 立替の申請と承認の業務知識「修正の条件」：立替を修正できるのは、申請者だけである。
  // 申請者でない人の修正も受け付ける。
  // 破れる性質：onlyByRightPerson
  action stepSaveByOther = plan("saveByOther")

  // 立替の申請と承認の永続化「操作の競合」：同じ領収書や同じ立替に二つの操作が同時に来たら、一つずつ順に確定する。後のほうは、先のほうの結果を見て、もう一度確かめる。
  // 立替の申請と承認の業務知識「修正の条件」：申請者は「申請中」か「否認」の立替を修正できる。
  // 修正できる状態かを、確定する時に確かめ直さない。
  // 破れる性質：approvedAsSeen
  action stepSaveAsRead = plan("saveAsRead")

  // 次の文は、修正を断るときを書いている。式は、当てはまらないことを確かめる。
  // 立替の申請と承認の業務知識「修正の条件」：修正後に支払日と支払額、使い道のいずれかが欠けている。または、支払日が未来の日付か、支払額が1円未満である
  // 申請できない内容への修正も受け付ける。
  // 破れる性質：bodyIsValid
  action stepSaveBadBody = plan("saveBadBody")

  // 次の文は、修正を断るときを書いている。式は、当てはまらないことを確かめる。
  // 立替の申請と承認の業務知識「修正の条件」：領収書を、別の領収書に取り替えようとしている
  // 領収書の取り替えを受け付ける。
  // 破れる性質：oneLive
  action stepSaveOtherReceipt = plan("saveOtherReceipt")

  // 立替の申請と承認の業務知識「承認と否認の条件」：承認と否認ができるのは、事業主だけである。
  // 事業主でない人の承認も受け付ける。
  // 破れる性質：onlyByRightPerson
  action stepApproveByOther = plan("approveByOther")

  // 立替の申請と承認の業務知識「承認と否認の条件」：立替が「申請中」である
  // 「申請中」でない立替の承認も受け付ける。
  // 破れる性質：recordsStay
  action stepApproveAnyState = plan("approveAnyState")

  // 立替の申請と承認の業務知識「承認と否認の条件」：事業主が立替を見た後に、申請者が立替を修正していない
  // 事業主が見た後に修正された立替の承認も受け付ける。
  // 破れる性質：approvedAsSeen
  action stepApproveUnseen = plan("approveUnseen")

  // 立替の申請と承認の永続化「満たすべき条件」：修正した回数が、事業主が見た時と同じである。
  // 修正されたかを、修正した回数ではなく、内容が同じかで見分けて承認する。
  // 破れる性質：decidedAsSeen
  action stepApproveByBody = plan("approveByBody")

  // 立替の申請と承認の業務知識「承認と否認の条件」：承認では、支払額の全額を承認している
  // 支払額の一部だけの承認も受け付ける。
  // 破れる性質：approvedInFull
  action stepApprovePart = plan("approvePart")

  // 立替の申請と承認の業務知識「承認と否認の条件」：承認と否認ができるのは、事業主だけである。
  // 事業主でない人の否認も受け付ける。
  // 破れる性質：onlyByRightPerson
  action stepDenyByOther = plan("denyByOther")

  // 立替の申請と承認の業務知識「承認と否認の条件」：立替が「申請中」である
  // 「申請中」でない立替の否認も受け付ける。
  // 破れる性質：recordsStay
  action stepDenyAnyState = plan("denyAnyState")

  // 立替の申請と承認の業務知識「承認と否認の条件」：事業主が立替を見た後に、申請者が立替を修正していない
  // 事業主が見た後に修正された立替の否認も受け付ける。
  // 破れる性質：decidedAsSeen
  action stepDenyUnseen = plan("denyUnseen")

  // 立替の申請と承認の永続化「満たすべき条件」：修正した回数が、事業主が見た時と同じである。
  // 修正されたかを、修正した回数ではなく、内容が同じかで見分けて否認する。
  // 破れる性質：decidedAsSeen
  action stepDenyByBody = plan("denyByBody")

  // 立替の申請と承認の永続化「記録する事実と時点」：修正を受け付けるたびに、修正した回数を一つ増やす。
  // 修正しても、修正した回数を増やさない。
  // 破れる性質：revisionTells
  action stepNoCount = plan("noCount")

  // 立替の申請と承認の業務知識「承認と否認の条件」：否認では、否認理由を書いている
  // 否認理由の無い否認も受け付ける。
  // 破れる性質：reasonGiven
  action stepDenyNoReason = plan("denyNoReason")

  // 立替の申請と承認の業務知識「取消しの条件」：立替を取り消せるのは、事業主だけである。
  // 事業主でない人の取消しも受け付ける。
  // 破れる性質：onlyByRightPerson
  action stepCancelByOther = plan("cancelByOther")

  // 立替の申請と承認の業務知識「取消しの条件」：事業主は、「承認」の立替を、理由を付けて取り消す。
  // 「承認」でない立替の取消しも受け付ける。
  // 破れる性質：cancelledWasApproved
  action stepCancelAnyState = plan("cancelAnyState")

  // 立替の申請と承認の業務知識「取消しの条件」：事業主は、「承認」の立替を、理由を付けて取り消す。
  // 取消し理由の無い取消しも受け付ける。
  // 破れる性質：reasonGiven
  action stepCancelNoReason = plan("cancelNoReason")

  // 立替の申請と承認の永続化「再送への応答」：依頼した人が望んだ結果がもう成り立っていれば、プロダクトは「もうそうなっている」と答える。
  // もう成り立っている依頼を、断ったと答える。
  // 破れる性質：sameRequestAnswered
  action stepRefuseAgain = plan("refuseAgain")

  // 立替の申請と承認の永続化「再送への応答」：ほかの従業員の申請も、同じ依頼とはみなさない。
  // ほかの従業員の申請も、同じ依頼とみなす。
  // 破れる性質：alreadyOnlyWhenTrue
  action stepSameForAnyone = plan("sameForAnyone")

  // 立替の申請と承認の永続化「再送への応答」：一つでも違えば、同じ依頼とはみなさず、いつもの条件で受けるか断る。
  // 内容が違う申請も、同じ依頼とみなす。
  // 破れる性質：alreadyOnlyWhenTrue
  action stepSameForAnyBody = plan("sameForAnyBody")

  // 立替の申請と承認の永続化「再送への応答」：その立替が、送られた内容のまま、「申請中」か「承認」である
  // 「申請中」の立替に同じ内容の修正がもう一度届いたら、新しい修正として数える。
  // 破れる性質：sameRequestAnswered
  action stepSameSaveCounts = plan("sameSaveCounts")

  // 立替の申請と承認の永続化「再送への応答」：事業主が見た後に修正されておらず、もう承認している
  // 立替の申請と承認の永続化「再送への応答」：事業主が見た後に修正されておらず、同じ理由で、もう否認している
  // 見た後に修正された立替への承認や否認にも、もうそうなっていると答える。
  // 破れる性質：alreadyOnlyWhenTrue
  action stepSameForAnyLook = plan("sameForAnyLook")

  // 立替の申請と承認の永続化「再送への応答」：前にある記録と日時は変えない。
  // もう一度届いた取消しで、取消し理由を書き換える。
  // 破れる性質：recordsStay
  action stepCancelAgain = plan("cancelAgain")
}
