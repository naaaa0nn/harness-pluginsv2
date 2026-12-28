// 同じ申込みの再送で、決まりの条件を一つずつ外したもの。
module same_application_before {
  import same_application.* from "./同じ申込みの二度送り"

  // 成立した予約があるかを、先に確かめた答えで判断する。
  // 破れる性質：sameAnswer
  action stepByOldView = {
    nondet id = SENDS.oneOf()
    any { others(id), commit(id, not(sends.get(id).sawNone), roomFree and not(started)) }
  }
  // 取消済みの予約を、成立した予約に数えない。
  // 破れる性質：onlyOnce
  action stepForgetCancelled = {
    nondet id = SENDS.oneOf()
    any { others(id), commit(id, made > 0 and not(cancelled), roomFree and not(started)) }
  }
}
