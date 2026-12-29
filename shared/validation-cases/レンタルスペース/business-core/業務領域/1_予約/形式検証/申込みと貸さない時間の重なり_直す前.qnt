// 申込みと貸さない時間の重なりから、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module reservation_overlap_before {
  import reservation_overlap.* from "./申込みと貸さない時間の重なり"

  action others(id: int, start: int): bool = any { read(id, start), cancel(id), unusable(id), tick, stutter }

  def timely(id: int): bool = inTime(id, requests.get(id).start)

  // 予約の永続化「操作の競合」：先に確定した予約を残す。後の申込みは断り、利用料の支払いも成立させない
  // 申込みを、先に確かめた空き時間のまま成立させる。
  // 破れる性質：noOverlap
  action stepBookByOldView = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, timely(id) and if (CLOSES.contains(id)) free(id, requests.get(id).start) else requests.get(id).sawFree) }
  }
  // 予約の永続化「操作の競合」：先に確定した予約か貸出停止時間を残し、後の操作を断る
  // 貸出停止時間を、先に確かめた空き時間のまま指定する。
  // 破れる性質：noOverlap
  action stepCloseByOldView = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, timely(id) and if (CLOSES.contains(id)) requests.get(id).sawFree else free(id, requests.get(id).start)) }
  }
  // 予約の業務知識「予約の申込み」：申し込む利用時間と清掃時間が、同じ部屋の予約済み時間とも、貸出停止時間とも重ならない
  // 清掃時間を見ずに、利用時間だけを比べる。
  // 破れる性質：noOverlap
  action stepIgnoreCleaning = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, timely(id) and otherActive(id).forall(o =>
      used(id, requests.get(id).start).intersect(used(o, requests.get(o).start)) == Set())) }
  }
  // 予約の業務知識「予約の終わり方」：その予約の利用時間と清掃時間は空き時間に戻り、別の借主が申し込める。
  // 取消済みの予約の時間を、空き時間に戻さない。
  // 破れる性質：refusedOnlyWhenTaken
  action stepKeepCancelled = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, timely(id) and REQUESTS.forall(o => o == id or (CLOSES.contains(id) and CLOSES.contains(o))
      or not(Set("active", "unusable", "cancelled").contains(requests.get(o).state))
      or held(id, requests.get(id).start).intersect(held(o, requests.get(o).start)) == Set())) }
  }
  // 予約の業務知識「誤解しやすい点」：利用不能の予約の利用時間と清掃時間は、予約済み時間のままである。
  // 利用不能の予約の、まだ過ぎていない時間を、空き時間に戻す。
  // 破れる性質：noOverlap
  action stepFreeUnusable = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, timely(id) and REQUESTS.forall(o => o == id or (CLOSES.contains(id) and CLOSES.contains(o)) or requests.get(o).state != "active"
      or held(id, requests.get(id).start).intersect(held(o, requests.get(o).start)) == Set())) }
  }
  // 予約の永続化「操作の競合」：利用開始時刻になっていたら、申込みを断り、利用料の支払いも成立させない
  // 申込みを、利用開始時刻より前に確かめた答えのまま、利用開始時刻から後でも成立させる。
  // 破れる性質：decidedBeforeStart
  action stepBookByOldTime = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, requests.get(id).sawBefore and free(id, requests.get(id).start)) }
  }
  // 予約の業務知識「貸出停止時間の指定」：すでに貸出停止時間になっている時間と重なる指定は、断らない。
  // 貸出停止時間を、ほかの貸出停止時間とも比べ、重なれば断る。
  // 破れる性質：refusedOnlyWhenTaken
  action stepRefuseCloseTwice = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { others(id, start), commit(id, timely(id) and REQUESTS.filter(o => o != id and holding(o)).forall(o =>
      held(id, requests.get(id).start).intersect(held(o, requests.get(o).start)) == Set())) }
  }
}
