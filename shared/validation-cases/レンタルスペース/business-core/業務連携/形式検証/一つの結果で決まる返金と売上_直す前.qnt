// 一つの結果で決まる返金と売上から、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module unusable_room_before {
  import unusable_room.* from "./一つの結果で決まる返金と売上"

  // 利用不能の予約の業務連携「利用不能の受付」：利用不能の受付を確定する時刻が、予約の利用開始時刻より後である
  // 利用開始時刻を過ぎる前にも受け付ける。
  // 破れる性質：bothFixed
  action stepReceiveBeforeStart = {
    nondet other = Set(0, 7, 21).oneOf()
    any { advance, cancel, receive(not(s.cancelled) and not(received), true, true), closeNow(other), stutter }
  }
  // 利用不能の予約の業務連携「利用不能の受付」：予約が取消済みではない
  // 取消済みの予約についても、利用不能の合意を受け付ける。
  // 破れる性質：overpaidIsRest
  action stepReceiveCancelled = {
    nondet other = Set(0, 7, 21).oneOf()
    any { advance, cancel, receive(s.now > START and not(received), true, true), closeNow(other), stutter }
  }
  // 利用不能の予約の業務連携「連携する事実と識別方法」：プロダクトは、一件の予約について、利用不能の合意を一度しか受け付けない。
  // 同じ予約の利用不能の合意を、もう一度受け付ける。
  // 破れる性質：refundOnce と overpaidIsRest
  action stepReceiveTwice = {
    nondet other = Set(0, 7, 21).oneOf()
    any { advance, cancel, receive(s.now > START and not(s.cancelled), true, true), closeNow(other), stutter }
  }
  // 利用不能の予約の業務連携「概要」：一つの利用不能の合意から、返金額と売上の両方を決める。
  // 売上だけを訂正し、返金額を決めない。
  // 破れる性質：bothFixed
  action stepOnlySales = {
    nondet other = Set(0, 7, 21).oneOf()
    any { advance, cancel, receive(acceptOk, false, true), closeNow(other), stutter }
  }
  // 利用不能の予約の業務連携「月次締めの前後による売上の訂正方法」：月次締めの時刻ちょうどかそれより後に受け付けた場合は、利用不能の受付時刻が属する月の支払明細から控除を始める。
  // 月次締めの時刻ちょうどの受付を、対象月の分にも次の対象月の分にも入れない。
  // 破れる性質：overpaidIsRest
  action stepSkipMidnight = {
    nondet other = Set(0, 7, 21).oneOf()
    any { advance, cancel, receive(acceptOk, true, s.now != 3), close(other, received and s.receivedAt != 3, true, true), stutter }
  }
  // 利用不能の予約の業務連携「月次締めの前後による売上の訂正方法」：月次締めの時刻ちょうどかそれより後に受け付けた場合は、利用不能の受付時刻が属する月の支払明細から控除を始める。
  // 遅れて動いた、受付時刻より前の対象月の月次締めでも控除する。
  // 破れる性質：deductedByRule
  action stepDeductEarly = {
    nondet other = Set(0, 7, 21).oneOf()
    any { advance, cancel, receiveNow, close(other, received, true, false), stutter }
  }
  // 利用不能の予約の業務連携「月次締めの前後による売上の訂正方法」：対象月の月次締めの時刻である翌月1日0時より前に、プロダクトが利用不能の合意を受け付けた場合は、売上を0円として計上する。
  // 月次締めの時刻より前の受付を読まずに、月次締めを行う。
  // 破れる性質：overpaidIsRest
  action stepCloseWithoutReading = {
    nondet other = Set(0, 7, 21).oneOf()
    any { advance, cancel, receiveNow, close(other, received and s.closed >= 1, true, true), stutter }
  }
  // 利用不能の予約の業務連携「控除しきれない未控除額は、次の支払明細へ繰り越す」：支払明細で控除しきれなかった未控除額は、控除し終えるまで次の支払明細へ繰り越す。
  // 控除しきれない未控除額を、次の支払明細へ繰り越さない。
  // 破れる性質：overpaidIsRest
  action stepForgetRest = {
    nondet other = Set(0, 7, 21).oneOf()
    any { advance, cancel, receiveNow, close(other, received, false, true), stutter }
  }
  // 利用不能の予約の業務連携「誤解しやすい点」：利用不能の受付には、利用終了時刻から数える期限が無い。
  // 利用終了時刻の月の月次締めの後は、利用不能の合意を受け付けない。
  // 破れる性質：noWrongRefusal
  action stepRefuseAfterClose = {
    nondet other = Set(0, 7, 21).oneOf()
    any { advance, cancel, receive(acceptOk and s.closed == 0, true, true), closeNow(other), stutter }
  }
}
