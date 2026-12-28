// 申込みと貸さない時間の登録で、決まりの条件を一つずつ外したもの。
module reservation_overlap_before {
  import reservation_overlap.* from "./申込みと貸さない時間の重なり"

  action others(id: int, start: int): bool = any { read(id, start), cancel(id), unusable(id), tick, stutter }

  def timely(id: int): bool = inTime(id, requests.get(id).start)

  // 申込みは、先に読んだ空きのまま成立させる。
  // 破れる性質：noOverlap
  action stepBookByOldView = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, timely(id) and if (id == LENDER) free(id, requests.get(id).start) else requests.get(id).sawFree) }
  }
  // 貸さない時間は、先に読んだ空きのまま登録する。
  // 破れる性質：noOverlap
  action stepCloseByOldView = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, timely(id) and if (id == LENDER) requests.get(id).sawFree else free(id, requests.get(id).start)) }
  }
  // 清掃時間を見ずに、利用時間だけを比べる。
  // 破れる性質：noOverlap
  action stepIgnoreCleaning = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, timely(id) and otherActive(id).forall(o =>
      used(id, requests.get(id).start).intersect(used(o, requests.get(o).start)) == Set())) }
  }
  // 取り消した予約の時間も、ふさがったままとみなす。
  // 破れる性質：refusedOnlyWhenTaken
  action stepKeepCancelled = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, timely(id) and REQUESTS.forall(o => o == id
      or not(Set("active", "unusable", "cancelled").contains(requests.get(o).state))
      or held(id, requests.get(id).start).intersect(held(o, requests.get(o).start)) == Set())) }
  }
  // 使えなかった予約の残りの時間を、空ける。
  // 破れる性質：noOverlap
  action stepFreeUnusable = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, timely(id) and REQUESTS.forall(o => o == id or requests.get(o).state != "active"
      or held(id, requests.get(id).start).intersect(held(o, requests.get(o).start)) == Set())) }
  }
  // 申込みは、始まる前に確かめた答えのまま、始まった後でも成立させる。
  // 破れる性質：decidedBeforeStart
  action stepBookByOldTime = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, requests.get(id).sawBefore and free(id, requests.get(id).start)) }
  }
}
