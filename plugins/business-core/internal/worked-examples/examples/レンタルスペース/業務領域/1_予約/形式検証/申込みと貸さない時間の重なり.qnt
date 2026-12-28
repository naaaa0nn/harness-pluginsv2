// 二人の申込みと、貸す人の貸さない時間の登録が重なっても、部屋の時間が重ならないかを調べる。
// 検証する資料：予約の永続化の「同じ部屋の時間を重ねて残さない」「操作が重なったとき」。
// 時間は30分を1とする。利用は2（1時間）、その直後の清掃は1、貸さない時間は1とする。
module reservation_overlap {
  type Request = { state: str, start: int, sawFree: bool }
  pure val REQUESTS = Set(1, 2, 3)
  pure val LENDER = 3            // 1と2は借りる人の申込み、3は貸さない時間の登録

  var requests: int -> Request
  var refusedThoughFree: bool    // 検査用。空いているのに断ったことがあるか

  // 部屋をふさぐ時間。予約は清掃時間まで、貸さない時間はその時間だけ。
  pure def held(id: int, start: int): Set[int] =
    if (id == LENDER) Set(start) else start.to(start + 2)
  // 利用する時間だけ。条件を外したモデルが使う。
  pure def used(id: int, start: int): Set[int] =
    if (id == LENDER) Set(start) else start.to(start + 1)

  def otherActive(id: int): Set[int] =
    REQUESTS.filter(o => o != id and requests.get(o).state == "active")
  def free(id: int, start: int): bool = otherActive(id).forall(o =>
    held(id, start).intersect(held(o, requests.get(o).start)) == Set())

  action init = all {
    requests' = REQUESTS.mapBy(_ => { state: "new", start: 0, sawFree: false }),
    refusedThoughFree' = false,
  }

  // 空きを読む。確定はまだしない。予約は1時間単位で始まる。
  action read(id: int, start: int): bool = all {
    requests.get(id).state == "new",
    id == LENDER or start % 2 == 0,
    requests' = requests.set(id, { state: "read", start: start, sawFree: free(id, start) }),
    refusedThoughFree' = refusedThoughFree,
  }
  // 成立させるか断るかを確定する。accept は、その判断である。
  action commit(id: int, accept: bool): bool = all {
    requests.get(id).state == "read",
    requests' = requests.setBy(id, r => r.with("state", if (accept) "active" else "refused")),
    refusedThoughFree' = (refusedThoughFree or (not(accept) and free(id, requests.get(id).start))),
  }
  action cancel(id: int): bool = all {
    id != LENDER, requests.get(id).state == "active",
    requests' = requests.setBy(id, r => r.with("state", "cancelled")),
    refusedThoughFree' = refusedThoughFree,
  }
  action stutter = all { requests' = requests, refusedThoughFree' = refusedThoughFree }

  // 今の決まり：確定する時点の予約と貸さない時間で判断する。
  action commitNow(id: int): bool = commit(id, free(id, requests.get(id).start))
  action step = {
    nondet id = REQUESTS.oneOf()
    nondet start = 0.to(6).oneOf()
    any { read(id, start), commitNow(id), cancel(id), stutter }
  }

  // 成立している予約の利用時間と清掃時間、貸さない時間は、どの二つも重ならない。
  val noOverlap = REQUESTS.forall(a => otherActive(a).forall(b => requests.get(a).state == "active" implies
    held(a, requests.get(a).start).intersect(held(b, requests.get(b).start)) == Set()))
  // 空いている時間の申込みや登録を断らない。
  val refusedOnlyWhenTaken = not(refusedThoughFree)

  run bookAndCloseTest = init.then(read(1, 0)).then(commitNow(1)).then(read(3, 3)).then(commitNow(3))
    .then(read(2, 4)).then(commitNow(2)).expect(REQUESTS.forall(id => requests.get(id).state == "active"))
  run bothSawFreeTest = init.then(read(1, 0)).then(read(3, 2))
    .expect(requests.get(1).sawFree and requests.get(3).sawFree)
    .then(commitNow(1)).then(commitNow(3)).expect(requests.get(3).state == "refused" and noOverlap)
  run cleaningTimeTest = init.then(read(1, 0)).then(commitNow(1)).then(read(2, 2)).then(commitNow(2))
    .expect(requests.get(2).state == "refused")
  run rebookAfterCancelTest = init.then(read(1, 0)).then(commitNow(1)).then(read(2, 0)).then(cancel(1))
    .then(commitNow(2)).expect(requests.get(2).state == "active")
}
