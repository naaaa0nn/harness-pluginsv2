// 使えなかった結果の受付で、取り決めの条件を一つずつ外したもの。
module unusable_room_before {
  import unusable_room.* from "./一つの結果で決まる返金と売上"

  // 同じ予約の結果を、二度受け付ける。
  // 破れる性質：refundOnce と salesMatchResult
  action stepReceiveTwice = any { advance, receive(2), decideRefund,
    closeUsedMonth(inUsedMonth), closeNextMonth(inNextMonth), stutter }
  // 締める時刻ちょうどの受付を、利用した月の分にも次の月の分にも入れない。
  // 破れる性質：salesMatchResult
  action stepSkipMidnight = any { advance, receive(1), decideRefund,
    closeUsedMonth(inUsedMonth), closeNextMonth(receivedAt > MIDNIGHT), stutter }
  // 締める時刻より前の受付を読まずに、利用した月の分を締める。
  // 破れる性質：salesMatchResult
  action stepCloseWithoutReading = any { advance, receive(1), decideRefund,
    closeUsedMonth(false), closeNextMonth(inNextMonth), stutter }
}
