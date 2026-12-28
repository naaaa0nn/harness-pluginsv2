// 使えなかった結果の受付で、取り決めの条件を一つずつ外したもの。
module unusable_room_before {
  import unusable_room.* from "./一つの結果で決まる返金と売上"

  // O1 ① 始まる時刻を過ぎる前にも受け付ける。
  // 破れる性質：bothFixed
  action stepReceiveBeforeStart = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receive(not(s.cancelled) and not(received), true, true), closeNow(other), stutter }
  }
  // O1 ② 取り消した予約の結果も受け付ける。
  // 破れる性質：overpaidIsRest
  action stepReceiveCancelled = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receive(s.now > START and not(received), true, true), closeNow(other), stutter }
  }
  // O1 ③ 同じ予約の結果を、もう一度受け付ける。
  // 破れる性質：refundOnce と overpaidIsRest
  action stepReceiveTwice = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receive(s.now > START and not(s.cancelled), true, true), closeNow(other), stutter }
  }
  // 売上だけを直し、返金を決めない。
  // 破れる性質：bothFixed
  action stepOnlySales = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receive(acceptOk, false, true), closeNow(other), stutter }
  }
  // 締める時刻ちょうどの受付を、利用した月の分にも次の月の分にも入れない。
  // 破れる性質：overpaidIsRest
  action stepSkipMidnight = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receive(acceptOk, true, s.now != 3), close(other, received and s.receivedAt != 3, true), stutter }
  }
  // 締める時刻より前の受付を読まずに締める。
  // 破れる性質：overpaidIsRest
  action stepCloseWithoutReading = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receiveNow, close(other, received and s.closed >= 1, true), stutter }
  }
  // 引ききれない額を、次の明細へ繰り越さない。
  // 破れる性質：overpaidIsRest
  action stepForgetRest = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receiveNow, close(other, received, false), stutter }
  }
  // 利用した月を締めた後は、結果を受け付けない。
  // 破れる性質：noWrongRefusal
  action stepRefuseAfterClose = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receive(acceptOk and s.closed == 0, true, true), closeNow(other), stutter }
  }
}
