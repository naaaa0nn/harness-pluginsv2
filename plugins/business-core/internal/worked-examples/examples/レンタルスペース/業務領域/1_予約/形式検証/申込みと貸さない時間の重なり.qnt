// 二人の借主の申込みと、貸主による貸出停止時間の指定が重なっても、部屋の予約済み時間と貸出停止時間が重ならないかを調べる。
// 申込みと取消しが、利用開始時刻より前に確定するかも調べる。
// 検証する資料：予約の抽象モデル。注釈の I、A、O、P は、その資料の記号である。
// 時間は30分を1とする。利用時間は2（1時間）、その直後の清掃時間は1、貸出停止時間は1とする。
// 利用開始時刻は、どの30分からでもよい。ほかの予約の清掃時間が終わる時刻からも始められるようにするためである。
module reservation_overlap {
  // sawFree と sawBefore は、確定する前に確かめた答え。確定したら消す。
  type Request = { state: str, start: int, sawFree: bool, sawBefore: bool }
  pure val REQUESTS = Set(1, 2, 3)
  pure val LENDER = 3            // 1と2は借主の申込み、3は貸出停止時間の指定

  var requests: int -> Request
  var now: int                   // 今の時刻
  var refusedThoughFree: bool    // 検査用。空き時間で、利用開始時刻より前なのに断ったことがあるか
  var decidedLate: bool          // 検査用。利用開始時刻から後に、予約を成立させるか取り消したことがあるか

  // 空き時間でなくなる時間。予約は清掃時間の終わりまで、貸出停止時間はその時間だけ。
  pure def held(id: int, start: int): Set[int] =
    if (id == LENDER) Set(start) else start.to(start + 2)
  // 利用時間だけ。条件を外したモデルが使う。
  pure def used(id: int, start: int): Set[int] =
    if (id == LENDER) Set(start) else start.to(start + 1)

  // 空き時間でなくしているか。利用不能の予約の時間も、空き時間に戻さない。
  def holding(id: int): bool = Set("active", "unusable").contains(requests.get(id).state)
  // 予約は、利用開始時刻より前にだけ確定できる。貸出停止時間には、この条件が無い。
  def inTime(id: int, start: int): bool = id == LENDER or now < start
  def otherActive(id: int): Set[int] =
    REQUESTS.filter(o => o != id and holding(o))
  def free(id: int, start: int): bool = otherActive(id).forall(o =>
    held(id, start).intersect(held(o, requests.get(o).start)) == Set())

  action init = all {
    requests' = REQUESTS.mapBy(_ => { state: "new", start: 0, sawFree: false, sawBefore: false }),
    now' = 0, refusedThoughFree' = false, decidedLate' = false,
  }

  // 空き時間かと、利用開始時刻より前かを確かめる。確定はまだしない。
  action read(id: int, start: int): bool = all {
    requests.get(id).state == "new",
    requests' = requests.set(id, { state: "read", start: start, sawFree: free(id, start), sawBefore: inTime(id, start) }),
    now' = now, refusedThoughFree' = refusedThoughFree, decidedLate' = decidedLate,
  }
  // 成立させるか断るかを確定する。判断と記録を一歩で行う（P2）。accept は、その判断である。
  action commit(id: int, accept: bool): bool = all {
    requests.get(id).state == "read",
    requests' = requests.setBy(id, r => r.with("state", if (accept) "active" else "refused")
      .with("sawFree", false).with("sawBefore", false)),
    now' = now,
    refusedThoughFree' = (refusedThoughFree or
      (not(accept) and free(id, requests.get(id).start) and inTime(id, requests.get(id).start))),
    decidedLate' = (decidedLate or (accept and not(inTime(id, requests.get(id).start)))),
  }
  action cancel(id: int): bool = all {
    id != LENDER, requests.get(id).state == "active", now < requests.get(id).start,
    requests' = requests.setBy(id, r => r.with("state", "cancelled")),
    now' = now, refusedThoughFree' = refusedThoughFree, decidedLate' = (decidedLate or now >= requests.get(id).start),
  }
  // O4 利用不能の合意を受け付ける。利用開始時刻を過ぎてからである。
  action unusable(id: int): bool = all {
    id != LENDER, requests.get(id).state == "active", now > requests.get(id).start,
    requests' = requests.setBy(id, r => r.with("state", "unusable")),
    now' = now, refusedThoughFree' = refusedThoughFree, decidedLate' = decidedLate,
  }
  action tick = all { now < 5, now' = now + 1, requests' = requests, refusedThoughFree' = refusedThoughFree, decidedLate' = decidedLate }
  action stutter = all { now' = now, requests' = requests, refusedThoughFree' = refusedThoughFree, decidedLate' = decidedLate }

  // 今の決まり（O1、O2）：確定する時点の予約と貸出停止時間、確定する時刻で判断する。
  action commitNow(id: int): bool = commit(id, free(id, requests.get(id).start) and inTime(id, requests.get(id).start))
  action step = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { read(id, start), commitNow(id), cancel(id), unusable(id), tick, stutter }
  }

  // I1 有効な予約の予約済み時間は、ほかの有効な予約の予約済み時間とも、貸出停止時間とも重ならない。
  val noOverlap = REQUESTS.forall(a => otherActive(a).forall(b => holding(a) implies
    held(a, requests.get(a).start).intersect(held(b, requests.get(b).start)) == Set()))
  // I3、I4、A2 予約の成立と取消しは、利用開始時刻より前に確定している。
  val decidedBeforeStart = not(decidedLate)
  // A1 空き時間で、利用開始時刻より前の申込みや、空き時間への貸出停止時間の指定を断らない。
  val refusedOnlyWhenTaken = not(refusedThoughFree)

  run bookAndCloseTest = init.then(read(1, 1)).then(commitNow(1)).then(read(3, 4)).then(commitNow(3))
    .then(read(2, 5)).then(commitNow(2)).expect(REQUESTS.forall(id => requests.get(id).state == "active"))
  // ほかの予約の清掃時間が終わる時刻を利用開始時刻とする予約が、成立する。
  run rightAfterCleaningTest = init.then(read(1, 1)).then(commitNow(1)).then(read(2, 4)).then(commitNow(2))
    .expect(requests.get(1).state == "active" and requests.get(2).state == "active" and noOverlap)
  run bothSawFreeTest = init.then(read(1, 1)).then(read(3, 3))
    .expect(requests.get(1).sawFree and requests.get(3).sawFree)
    .then(commitNow(1)).then(commitNow(3)).expect(requests.get(3).state == "refused" and noOverlap)
  run cleaningTimeTest = init.then(read(1, 1)).then(commitNow(1)).then(read(2, 3)).then(commitNow(2))
    .expect(requests.get(2).state == "refused")
  run rebookAfterCancelTest = init.then(read(1, 1)).then(commitNow(1)).then(read(2, 1)).then(cancel(1))
    .then(commitNow(2)).expect(requests.get(2).state == "active")
  // 利用開始時刻より前に確かめても、利用開始時刻ちょうどに確定する申込みは断る。
  run lateBookingTest = init.then(read(1, 1)).expect(requests.get(1).sawBefore)
    .then(tick).then(commitNow(1)).expect(requests.get(1).state == "refused" and decidedBeforeStart)
  // 利用不能の予約の清掃時間への申込みを断る。
  run unusableStaysTest = init.then(read(1, 1)).then(commitNow(1)).then(tick).then(tick).then(unusable(1))
    .then(read(2, 3)).then(commitNow(2)).expect(requests.get(2).state == "refused" and noOverlap)
}
