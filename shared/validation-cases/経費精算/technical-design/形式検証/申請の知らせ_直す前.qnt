// 申請の知らせ.qnt の決まりを、一つずつ外す。結果は検証の記録.md にある。
module notice_before {
  import notice.* from "./申請の知らせ"

  // メールを送る前に、立替の行に、送ったと書く。
  // 破れる性質：markedOnlyAfterSent
  action stepMarkFirst = plan("markFirst")

  // メールのサービスの応答を待たずに、送ったと書く。
  // 破れる性質：markedOnlyAfterSent
  action stepMarkWithoutReply = plan("markWithoutReply")

  // 立替の行をコミットする前に、メールを送る。
  // 破れる性質：sentOnlyForClaim
  action stepSendBeforeCommit = plan("sendBeforeCommit")

  // 否認された立替が直されて「申請中」に戻っても、送った日時を空にしない。
  // 破れる性質：markedOnlyAfterSent
  action stepKeepMark = plan("keepMark")

  // 送り始めた後に直されていても、送ったと書く。
  // 破れる性質：markedOnlyAfterSent
  action stepMarkAnyRevision = plan("markAnyRevision")

  // 送るのは、申請を受け付けた直後の一度だけにする。
  // 破れる性質：sentWithoutRetry
  action stepNoRetry = plan("noRetry")
  temporal sentWithoutRetry = sentInTheEnd("noRetry")
}
