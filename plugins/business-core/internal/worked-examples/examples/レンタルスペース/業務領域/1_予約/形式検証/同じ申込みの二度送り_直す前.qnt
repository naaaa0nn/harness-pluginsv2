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
    any { others(id), commit(id, made > 0 and not(cancelled), roomFree and not(started)) }
  }
}
