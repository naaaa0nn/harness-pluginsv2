// 同じ申込みの二度送りから、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module same_application_before {
  import same_application.* from "./同じ申込みの二度送り"

  // 予約の永続化「操作の競合」：一度目の申込みで成立した予約を残し、二度目の申込みにも、予約が成立したと答える
  // 成立した予約があるかを、先に確かめた答えで判断する。
  // 破れる性質：sameAnswer
  action stepByOldView = {
    nondet id = SENDS.oneOf()
    any { others(id), commit(id, not(sends.get(id).sawNone), roomFree and not(started)) }
  }
  // 予約の永続化「保存の保証」：成立した後に取消済みになった予約も、成立したことに数える。
  // 取消済みの予約を、成立した予約に数えない。
  // 破れる性質：onlyOnce
  action stepForgetCancelled = {
    nondet id = SENDS.oneOf()
    any { others(id), commit(id, bookingOf(id).made > 0 and not(bookingOf(id).cancelled), roomFree and not(started)) }
  }
  // 予約の永続化「保存の保証」：予約の申込みだけは、どの申込みかを残して見分ける。
  // どの申込みかを見ずに、同じ借主の、同じ部屋の同じ利用時間の予約が成立したことがあるかで判断する。
  // 破れる性質：acceptedHasBooking
  action stepBySameTime = {
    nondet id = SENDS.oneOf()
    any { others(id), commit(id, APPLICATIONS.exists(a => bookings.get(a).made > 0), roomFree and not(started)) }
  }
  // 予約の永続化「保存の保証」：一度目が断られた申込みの再送。このときは、再送された時の空き時間で改めて決める。
  // 一度断った申込みの再送を、いつも断る。
  // 破れる性質：refusedOnlyWhenTaken
  action stepKeepRefusal = {
    nondet id = SENDS.oneOf()
    any { others(id), commit(id, bookingOf(id).made > 0, roomFree and not(started)
      and SENDS.forall(o => applicationOf(o) == applicationOf(id) implies sends.get(o).state != "refused")) }
  }
}
