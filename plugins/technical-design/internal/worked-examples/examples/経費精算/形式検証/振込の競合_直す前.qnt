// 振込の競合.qnt の決まりを、一つずつ外す。結果は検証の記録.md にある。
module transfer_before {
  import transfer.* from "./振込の競合"

  // 記録があるかを、残す時に確かめず、送った時に読んだ答えで決める。
  // 破れる性質：onlyOne
  action stepAsRead = plan("asRead")

  // 送った内容がもう成り立っていても、別の画面には断ったと答える。
  // 破れる性質：sameTold
  action stepRefuseSame = plan("refuseSame")

  // 内容を比べずに、もう記録してあると答える。
  // 破れる性質：otherRefused
  action stepAnyContent = plan("anyContent")

  // もう記録してあるかより先に、取り消されているかを確かめて断る。
  // 破れる性質：sameTold
  action stepRefuseCancelled = plan("refuseCancelled")

  // 同じ要求IDの結果を探さず、送り直しも初めての要求として扱う。
  // 破れる性質：sameReply、onceEach
  action stepNoResult = plan("noResult")

  // 取り消した立替も、同じ領収書の立替に数える。
  // 破れる性質：freeAccepted
  action stepCountCancelled = plan("countCancelled")

  // 見た後に直されたかを確かめずに、答えを受け付ける。
  // 破れる性質：otherRefused
  action stepIgnoreRevision = plan("ignoreRevision")
}
