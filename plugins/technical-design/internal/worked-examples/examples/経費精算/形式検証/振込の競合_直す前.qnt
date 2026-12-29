// 振込の競合.qnt の決まりを、一つずつ外す。結果は検証の記録.md にある。
module transfer_before {
  import transfer.* from "./振込の競合"

  // 振込の行があるかを、残す時に確かめず、送った時に読んだ答えで決める。
  // 破れる性質：onlyOne
  action stepAsRead = plan("asRead")

  // 同じ日時の振込がもう記録されていても、別の画面には断ったと答える。
  // 破れる性質：sameTransferTold
  action stepRefuseSame = plan("refuseSame")

  // 日時を比べずに、もう記録してあると答える。
  // 破れる性質：otherRefused
  action stepAnyTime = plan("anyTime")

  // もう記録してあるかより先に、取り消されているかを確かめて断る。
  // 破れる性質：sameTransferTold
  action stepRefuseCancelled = plan("refuseCancelled")

  // 同じ要求IDの結果を探さず、送り直しも初めての要求として扱う。
  // 破れる性質：sameReply
  action stepNoResult = plan("noResult")
}
