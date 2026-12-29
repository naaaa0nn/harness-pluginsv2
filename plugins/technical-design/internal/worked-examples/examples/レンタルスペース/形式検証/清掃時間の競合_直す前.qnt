// 設計の条件を一つずつ外したモデル。どれも、壊れる順序が見つかるはずである。
module RoomConflictBefore {
  import RoomConflict.* from "./清掃時間の競合"

  // 空きを、ロックを取る前に見た答えで決める。
  // 破れる性質：noOverlap
  action stepNoReread = {
    nondet id = REQUESTS.oneOf()
    any { others(id), decide(id, isKept(id), views.get(id).free, isEarly(id)) }
  }
  // 同じ申込みキーの予約を、ロックを取る前にだけ探す。
  // 破れる性質：sameAnswer
  action stepFindBeforeLock = {
    nondet id = REQUESTS.oneOf()
    any { others(id), decide(id, views.get(id).found, isFree, isEarly(id)) }
  }
  // 取り消された予約を、残っている予約に数えない。
  // 破れる性質：bookedOnce
  action stepForgetCancelled = {
    nondet id = REQUESTS.oneOf()
    any { others(id), decide(id, holding.contains(keyOf(id)), isFree, isEarly(id)) }
  }
  // 利用が始まる時刻より前かを、ロックを取る前に見た答えで決める。
  // 破れる性質：beforeStart
  action stepClockBeforeLock = {
    nondet id = REQUESTS.oneOf()
    any { others(id), decide(id, isKept(id), isFree, views.get(id).early) }
  }
}
