// 振込の記録と取消しの前後から、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module transfer_and_cancel_before {
  import transfer_and_cancel.* from "./振込の記録と取消しの前後"

  // 立替の返済の業務知識「振込の記録の条件」：振込を記録できるのは、事業主だけである。
  // 事業主でない人の記録も残す。
  // 破れる性質：onlyByBoss
  action stepByOther = plan("byOther")

  // 立替の返済の業務知識「振込の記録の条件」：事業主が承認したことのある立替である
  // 承認したことの無い立替の振込も記録する。
  // 破れる性質：approvedFirst
  action stepNotApproved = plan("notApproved")

  // 立替の返済の永続化「操作の競合」：同じ立替に二つの操作が同時に来たら、一つずつ順に確定する。後のほうは、先のほうの結果を見て、もう一度確かめる。
  // 立替の返済の業務知識「振込の記録の条件」：この立替の振込が、まだ記録されていない
  // 振込の記録があるかを、先に読んだ答えで決める。
  // 破れる性質：onlyOnce
  action stepAsRead = plan("asRead")

  // 立替の返済の業務知識「振込の記録の条件」：振り込んだのが、この立替一件の全額である
  // 全額でない振込も記録する。
  // 破れる性質：fullAmount
  action stepPart = plan("part")

  // 立替の返済の業務知識「振込の記録の条件」：振込日時が、まだ来ていない日時ではない
  // まだ来ていない日時の振込も記録する。
  // 破れる性質：notFuture
  action stepFuture = plan("future")

  // 立替の返済の業務知識「振込の記録の条件」：取り消した立替なら、振込日時が、取消し日時と同じか、それより前である
  // 取り消した後に行った振込も記録する。
  // 破れる性質：beforeCancel
  action stepAnyTransfer = plan("anyTransfer")

  // 立替の返済の永続化「操作の競合」：同じ立替に二つの操作が同時に来たら、一つずつ順に確定する。後のほうは、先のほうの結果を見て、もう一度確かめる。
  // 立替の返済の業務知識「振込の記録の条件」：取り消した立替なら、振込日時が、取消し日時と同じか、それより前である
  // 取り消されたかを、先に読んだ答えで決める。
  // 破れる性質：beforeCancel
  action stepCancelAsRead = plan("cancelAsRead")

  // 立替の返済の業務知識「振込の記録の条件」：取り消した立替なら、振込日時が、取消し日時と同じか、それより前である
  // 取り消した立替の振込を、いつの分でも断る。
  // 破れる性質：refusedOnlyWhenUnmet
  action stepRefuseCancelled = plan("refuseCancelled")

  // 立替の返済の業務知識「振込の記録の条件」：返済期限を過ぎた振込も、同じ条件で記録できる。
  // 返済期限を過ぎた振込を断る。
  // 破れる性質：refusedOnlyWhenUnmet
  action stepRefuseLate = plan("refuseLate")

  // 立替の返済の業務知識「振込の記録の条件」：事業主が立替を承認する前に振り込んでいても、承認した後なら、その振込を記録できる。
  // 承認する前に行った振込を、承認した後でも断る。
  // 破れる性質：refusedOnlyWhenUnmet
  action stepRefuseEarly = plan("refuseEarly")

  // 立替の返済の業務知識「人の責任範囲」：プロダクトは、振込の記録を直すことも消すことも受け付けない。
  // 取り消したら、振込の記録も消す。
  // 破れる性質：recordStays
  action stepEraseOnCancel = plan("eraseOnCancel")

  // 立替の返済の業務知識「返済期限の経過による変化」：未返済額は変わらず、遅れた分を上乗せすることも無い。
  // 返済期限を過ぎたら、未返済額を無くす。
  // 破れる性質：owedStays
  action stepDropOverdue = plan("dropOverdue")

  // 立替の返済の業務知識「振込の記録の条件」：振込日が、支払日と同じか、その後である
  // 支払日より前の振込も記録する。
  // 破れる性質：afterPaid
  action stepBeforePaid = plan("beforePaid")

  // 立替の返済の業務知識「振込の記録の条件」：振込日が、支払日と同じか、その後である
  // 支払日と同じ日の振込を断る。
  // 破れる性質：refusedOnlyWhenUnmet
  action stepRefuseSameDay = plan("refuseSameDay")

  // 立替の申請と承認の永続化「再送への応答」：依頼した人が望んだ結果がもう成り立っていれば、プロダクトは「もうそうなっている」と答える。
  // もう記録してある振込を、断ったと答える。
  // 破れる性質：sameRequestAnswered
  action stepRefuseAgain = plan("refuseAgain")

  // 立替の返済の永続化「操作の競合」：同じとみなすのは、同じ立替の全額を、同じ日時に振り込んだという記録である。
  // 別の日時の振込も、同じ記録とみなす。
  // 破れる性質：alreadyOnlyWhenTrue
  action stepSameForAnyTime = plan("sameForAnyTime")
}
