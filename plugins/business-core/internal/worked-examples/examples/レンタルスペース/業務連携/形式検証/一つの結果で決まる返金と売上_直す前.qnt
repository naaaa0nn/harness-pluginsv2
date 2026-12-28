// 利用不能の受付で、決まりの条件を一つずつ外したもの。
module unusable_room_before {
  import unusable_room.* from "./一つの結果で決まる返金と売上"

  // O1 ① 利用開始時刻を過ぎる前にも受け付ける。
  // 破れる性質：bothFixed
  action stepReceiveBeforeStart = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receive(not(s.cancelled) and not(received), true, true), closeNow(other), stutter }
  }
  // O1 ② 取消済みの予約についても、利用不能の合意を受け付ける。
  // 破れる性質：overpaidIsRest
  action stepReceiveCancelled = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receive(s.now > START and not(received), true, true), closeNow(other), stutter }
  }
  // O1 ③ 同じ予約の利用不能の合意を、もう一度受け付ける。
  // 破れる性質：refundOnce と overpaidIsRest
  action stepReceiveTwice = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receive(s.now > START and not(s.cancelled), true, true), closeNow(other), stutter }
  }
  // 売上だけを訂正し、返金額を決めない。
  // 破れる性質：bothFixed
  action stepOnlySales = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receive(acceptOk, false, true), closeNow(other), stutter }
  }
  // 月次締めの時刻ちょうどの受付を、対象月の分にも次の対象月の分にも入れない。
  // 破れる性質：overpaidIsRest
  action stepSkipMidnight = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receive(acceptOk, true, s.now != 3), close(other, received and s.receivedAt != 3, true), stutter }
  }
  // 月次締めの時刻より前の受付を読まずに、月次締めを行う。
  // 破れる性質：overpaidIsRest
  action stepCloseWithoutReading = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receiveNow, close(other, received and s.closed >= 1, true), stutter }
  }
  // 控除しきれない未控除額を、次の支払明細へ繰り越さない。
  // 破れる性質：overpaidIsRest
  action stepForgetRest = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receiveNow, close(other, received, false), stutter }
  }
  // 利用終了時刻の月の月次締めの後は、利用不能の合意を受け付けない。
  // 破れる性質：noWrongRefusal
  action stepRefuseAfterClose = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receive(acceptOk and s.closed == 0, true, true), closeNow(other), stutter }
  }
}
