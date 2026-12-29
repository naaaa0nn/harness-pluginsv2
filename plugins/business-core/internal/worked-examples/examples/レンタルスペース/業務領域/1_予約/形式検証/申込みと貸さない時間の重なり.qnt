// 二人の借主の申込みと、貸主による二つの貸出停止時間の指定が重なっても、部屋の予約済み時間と貸出停止時間が重ならないかを調べる。
// 申込みと取消しが、利用開始時刻より前に確定するかも調べる。
// 検証する資料：予約の業務知識、予約の永続化、利用不能の予約の業務連携。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 時間は30分を1とする。利用時間は2（1時間）、その直後の清掃時間は1、貸出停止時間は1とする。
// 利用開始時刻は、どの30分からでもよい。ほかの予約の清掃時間が終わる時刻からも始められるようにするためである。
module reservation_overlap {
  // sawFree と sawBefore は、確定する前に確かめた答え。確定したら消す。
  type Request = { state: str, start: int, sawFree: bool, sawBefore: bool }
  pure val REQUESTS = Set(1, 2, 3, 4)
  pure val CLOSES = Set(3, 4)    // 1と2は借主の申込み、3と4は貸出停止時間の指定

  var requests: int -> Request
  var now: int                   // 今の時刻
  var refusedThoughFree: bool    // 検査用。空き時間で、利用開始時刻より前なのに断ったことがあるか
  var decidedLate: bool          // 検査用。利用開始時刻から後に、予約を成立させるか取り消したことがあるか

  // 予約の業務知識「部屋の時間の区分」：予約の利用時間と、その直後の清掃時間である。取消済みの予約の時間は含めない。利用不能の予約の時間は、残りの時間も含める。
  // 空き時間でなくなる時間。予約は清掃時間の終わりまで、貸出停止時間はその時間だけ。
  pure def held(id: int, start: int): Set[int] =
    if (CLOSES.contains(id)) Set(start) else start.to(start + 2)
  // 利用時間だけ。条件を外したモデルが使う。
  pure def used(id: int, start: int): Set[int] =
    if (CLOSES.contains(id)) Set(start) else start.to(start + 1)

  // 予約の業務知識「予約の終わり方」：その予約の利用時間と清掃時間は空き時間に戻り、別の借主が申し込める。
  // 予約の業務知識「誤解しやすい点」：利用不能の予約の利用時間と清掃時間は、予約済み時間のままである。
  def holding(id: int): bool = Set("active", "unusable").contains(requests.get(id).state)
  // 予約の業務知識「予約の申込み」：プロダクトが申込みを確定する時刻が、利用開始時刻より前である
  // 貸出停止時間の指定には、この条件が無い。
  def inTime(id: int, start: int): bool = CLOSES.contains(id) or now < start
  // 予約の業務知識「貸出停止時間の指定」：すでに貸出停止時間になっている時間と重なる指定は、断らない。
  // 比べる相手。貸出停止時間どうしは比べない。
  def otherActive(id: int): Set[int] =
    REQUESTS.filter(o => o != id and holding(o) and not(CLOSES.contains(id) and CLOSES.contains(o)))
  // 予約の業務知識「予約の申込み」：申し込む利用時間と清掃時間が、同じ部屋の予約済み時間とも、貸出停止時間とも重ならない
  // 予約の業務知識「貸出停止時間の指定」：指定された時間が、同じ部屋の予約済み時間と重ならない
  def free(id: int, start: int): bool = otherActive(id).forall(o =>
    held(id, start).intersect(held(o, requests.get(o).start)) == Set())

  // ---- 検査に使う式。判定の式を使わず、始まりと終わりの時刻から別に書く ----
  // 予約の業務知識「清掃時間」：清掃時間は、利用終了時刻から30分間である。
  pure def endOf(id: int, start: int): int = if (id <= 2) start + 2 + 1 else start + 1
  // 予約の業務知識「部屋の時間の区分」：ほかの予約済み時間や貸出停止時間が終わる時刻を利用開始時刻に選んでも、その境目では時間は重ならない。
  // 予約の業務知識「貸出停止時間の指定」：貸出停止時間が重なっても、その時間に部屋を貸し出せないことは変わらない。
  // 片方でも予約なら、一方が終わる前にもう一方が始まると、重なりとみなす。
  def clashes(id: int, start: int, o: int): bool = val r = requests.get(o) and {
    id != o, id <= 2 or o <= 2, r.state == "active" or r.state == "unusable",
    start < endOf(o, r.start), r.start < endOf(id, start),
  }
  // 条件を満たす申込みか、貸出停止時間の指定か。
  def shouldAccept(id: int, start: int): bool = not(REQUESTS.exists(o => clashes(id, start, o))) and (id > 2 or start > now)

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
  // 予約の永続化「操作の競合」：どの場合も、プロダクトは操作を一つずつ順に確定し、後の操作は、先に確定したものを確かめてから答える。
  // 成立させるか断るかを確定する。確かめ直すことと残すことを一歩で行い、間に別の操作を入れない。accept は、その判断である。
  action commit(id: int, accept: bool): bool = all {
    requests.get(id).state == "read",
    requests' = requests.setBy(id, r => r.with("state", if (accept) "active" else "refused")
      .with("sawFree", false).with("sawBefore", false)),
    now' = now,
    refusedThoughFree' = (refusedThoughFree or
      (not(accept) and shouldAccept(id, requests.get(id).start))),
    decidedLate' = (decidedLate or (accept and id <= 2 and now >= requests.get(id).start)),
  }
  // 予約の業務知識「予約の取消し」：プロダクトが取消しを確定する時刻が、利用開始時刻より前である
  action cancel(id: int): bool = all {
    not(CLOSES.contains(id)), requests.get(id).state == "active", now < requests.get(id).start,
    requests' = requests.setBy(id, r => r.with("state", "cancelled")),
    now' = now, refusedThoughFree' = refusedThoughFree, decidedLate' = (decidedLate or now >= requests.get(id).start),
  }
  // 利用不能の予約の業務連携「利用不能の受付」：利用不能の受付を確定する時刻が、予約の利用開始時刻より後である
  action unusable(id: int): bool = all {
    not(CLOSES.contains(id)), requests.get(id).state == "active", now > requests.get(id).start,
    requests' = requests.setBy(id, r => r.with("state", "unusable")),
    now' = now, refusedThoughFree' = refusedThoughFree, decidedLate' = decidedLate,
  }
  action tick = all { now < 5, now' = now + 1, requests' = requests, refusedThoughFree' = refusedThoughFree, decidedLate' = decidedLate }
  action stutter = all { now' = now, requests' = requests, refusedThoughFree' = refusedThoughFree, decidedLate' = decidedLate }

  // 予約の永続化「操作の競合」：どの場合も、プロダクトは操作を一つずつ順に確定し、後の操作は、先に確定したものを確かめてから答える。
  // 確定する時点の予約、貸出停止時間、時刻で判断する。
  action commitNow(id: int): bool = commit(id, free(id, requests.get(id).start) and inTime(id, requests.get(id).start))
  action step = {
    nondet id = REQUESTS.oneOf()
    nondet start = 1.to(5).oneOf()
    any { read(id, start), commitNow(id), cancel(id), unusable(id), tick, stutter }
  }

  // 予約の業務知識「常に成り立つ条件」：一つの部屋の予約済み時間は、ほかの予約の予約済み時間とも、貸出停止時間とも重ならない。
  val noOverlap = REQUESTS.forall(a => Set("active", "unusable").contains(requests.get(a).state) implies
    REQUESTS.forall(b => not(clashes(a, requests.get(a).start, b))))
  // 予約の業務知識「予約の申込み」：プロダクトが申込みを確定する時刻が、利用開始時刻より前である
  // 予約の業務知識「予約の取消し」：プロダクトが取消しを確定する時刻が、利用開始時刻より前である
  val decidedBeforeStart = not(decidedLate)
  // 予約の業務知識「予約の申込み」：プロダクトは次の表の条件を確かめ、すべて満たせば、利用料の支払いと予約を同時に成立させる。
  // 予約の業務知識「貸出停止時間の指定」：プロダクトは、次の二つを満たせば、指定された時間を貸出停止時間にする。
  // 空き時間で、利用開始時刻より前の申込みと、空き時間への貸出停止時間の指定を断らない。
  val refusedOnlyWhenTaken = not(refusedThoughFree)

  run bookAndCloseTest = init.then(read(1, 1)).then(commitNow(1)).then(read(3, 4)).then(commitNow(3))
    .then(read(2, 5)).then(commitNow(2)).expect(Set(1, 2, 3).forall(id => requests.get(id).state == "active"))
  // 予約の業務知識「貸出停止時間の指定」：すでに貸出停止時間になっている時間と重なる指定は、断らない。
  run closeTwiceTest = init.then(read(3, 2)).then(commitNow(3)).then(read(4, 2)).then(commitNow(4))
    .expect(requests.get(3).state == "active" and requests.get(4).state == "active" and noOverlap)
  // 予約の業務知識「部屋の時間の区分」：ほかの予約済み時間や貸出停止時間が終わる時刻を利用開始時刻に選んでも、その境目では時間は重ならない。
  run rightAfterCleaningTest = init.then(read(1, 1)).then(commitNow(1)).then(read(2, 4)).then(commitNow(2))
    .expect(requests.get(1).state == "active" and requests.get(2).state == "active" and noOverlap)
  run bothSawFreeTest = init.then(read(1, 1)).then(read(3, 3))
    .expect(requests.get(1).sawFree and requests.get(3).sawFree)
    .then(commitNow(1)).then(commitNow(3)).expect(requests.get(3).state == "refused" and noOverlap)
  run cleaningTimeTest = init.then(read(1, 1)).then(commitNow(1)).then(read(2, 3)).then(commitNow(2))
    .expect(requests.get(2).state == "refused")
  run rebookAfterCancelTest = init.then(read(1, 1)).then(commitNow(1)).then(read(2, 1)).then(cancel(1))
    .then(commitNow(2)).expect(requests.get(2).state == "active")
  // 予約の業務知識「予約の申込み」：申込みの確定が利用開始時刻ちょうどになる場合、プロダクトは申込みを断る。
  run lateBookingTest = init.then(read(1, 1)).expect(requests.get(1).sawBefore)
    .then(tick).then(commitNow(1)).expect(requests.get(1).state == "refused" and decidedBeforeStart)
  // 予約の業務知識「誤解しやすい点」：利用不能の予約の利用時間と清掃時間は、予約済み時間のままである。
  run unusableStaysTest = init.then(read(1, 1)).then(commitNow(1)).then(tick).then(tick).then(unusable(1))
    .then(read(2, 3)).then(commitNow(2)).expect(requests.get(2).state == "refused" and noOverlap)
}
