// 外の予定が何度直されても、貸す人がいまの重なりを知り、重なると分かっている約束を増やさないか（条件を外したもの）。
// 性質と捨てたものは「外の予定と変更の同意.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module calendar_entry_before {
  // 時間は、1から3の区切りで表す。a1 は予約Aの元の求め、a2 はその変更、b1 は予約Bの申込みである。
  pure val REQUESTS: Set[str] = Set("a1", "a2", "b1")
  pure def use(r: str): Set[int] = if (r == "a1") Set(1, 2) else if (r == "a2") Set(2, 3) else Set(3)
  pure def booking(r: str): str = if (r == "b1") "B" else "A"
  pure val TIMES: Set[Set[int]] = Set(Set(), Set(2), Set(3))

  type State = {
    time: Set[int],               // 外の予定が塞いでいる時間。空なら、まだ届いていないか、消えた
    held: Set[str],               // 押さえている求め
    notified: str -> Set[int],    // 求めごとの、最後に知らせた重なりの時間。一度も知らせていなければ空
    addedDouble: bool,            // 重なると分かっている約束を増やした（検査のための記録）
  }
  var s: State

  action init = s' = { time: Set(), held: Set("a1"), notified: REQUESTS.mapBy(_ => Set()), addedDouble: false }
  // 押さえている求めごとの、いまの重なり
  pure def overlapIn(t: State): str -> Set[int] =
    REQUESTS.mapBy(r => if (r.in(t.held)) use(r).intersect(t.time) else Set())
  // 重なりが変わった求めごとに、いまの重なりを知らせる。無くなったことも知らせる。
  pure def told(t: State): State = { ...t, notified: overlapIn(t) }

  // 外の予定が届くか、直されるか、消える。
  action arrive(e: Set[int]): bool = s' = told({ ...s, time: e })
  pure def newly(t: State, r: str): Set[int] = if (r == "a2" and "a1".in(t.held)) use("a2").exclude(use("a1")) else use(r)
  pure def canHold(t: State, r: str): bool = and {
    not(r.in(t.held)), r == "a2" implies "a1".in(t.held),
    t.held.forall(q => booking(q) != booking(r) implies use(q).intersect(use(r)) == Set()),
    newly(t, r).intersect(t.time) == Set(),
  }
  action hold(r: str): bool = all { canHold(s, r), s' = told({ ...s, held: s.held.union(Set(r)) }) }
  // 変更への同意。最後の重なりの知らせが届いているとして、約束してよければ、a1 を手放して a2 だけを残す。
  def agreed: State = { ...s, held: s.held.exclude(Set("a1")), notified: s.notified.set("a1", Set()),
    addedDouble: s.addedDouble or use("a2").intersect(s.time).size() > use("a1").intersect(s.time).size() }
  action agree: bool = all { Set("a1", "a2").subseteq(s.held), newly(s, "a2").intersect(s.time) == Set(), s' = agreed }
  action release(r: str): bool = all { r.in(s.held), s' = { ...s, held: s.held.exclude(Set(r)), notified: s.notified.set(r, Set()) } }
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet r = REQUESTS.oneOf()
    nondet e = TIMES.oneOf()
    any { arrive(e), hold(r), agree, release(r) }
  }
  // 一度知らせた後は、時間が変わっても知らせない。
  action arriveNotifyingOnce(e: Set[int]): bool =
    s' = if (REQUESTS.forall(q => s.notified.get(q) == Set())) told({ ...s, time: e }) else { ...s, time: e }
  action stepNotifyFirstOnly = {
    nondet r = REQUESTS.oneOf()
    nondet e = TIMES.oneOf()
    any { arriveNotifyingOnce(e), hold(r), agree, release(r) }
  }
  // 重なりが無くなったことは知らせない。
  action arriveNoEnd(e: Set[int]): bool = {
    val o = overlapIn({ ...s, time: e })
    s' = { ...s, time: e, notified: REQUESTS.mapBy(q => if (o.get(q) == Set()) s.notified.get(q) else o.get(q)) }
  }
  action stepNoEndNotice = {
    nondet r = REQUESTS.oneOf()
    nondet e = TIMES.oneOf()
    any { arriveNoEnd(e), hold(r), agree, release(r) }
  }
  // すでに約束した時間に外の予定が重なる変更を押さえた時に、その重なりを知らせない。
  action holdSilently(r: str): bool = all { canHold(s, r), s' = { ...s, held: s.held.union(Set(r)) } }
  action stepHoldSilently = {
    nondet r = REQUESTS.oneOf()
    nondet e = TIMES.oneOf()
    any { arrive(e), holdSilently(r), agree, release(r) }
  }
  // 同意を受け付ける時に、外の予定を確かめない。
  action agreeUnchecked: bool = all { Set("a1", "a2").subseteq(s.held), s' = agreed }
  action stepAgreeUnchecked = {
    nondet r = REQUESTS.oneOf()
    nondet e = TIMES.oneOf()
    any { arrive(e), hold(r), agreeUnchecked, release(r) }
  }

  // 押さえている求めごとに、最後に知らせた重なりが、いまの重なりと同じである。
  val hostKnows = s.held.forall(r => s.notified.get(r) == use(r).intersect(s.time))
  // 承認や同意で、外の予定と借りる人が同時に部屋にいる時間は増えない。
  val noAddedDouble = not(s.addedDouble)
}
