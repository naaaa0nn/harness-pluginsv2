// 外の予定が何度直されても、貸す人がいまの重なりを知り、重なると分かっている約束を増やさないか。
// 確かめる決まりと性質：
//   貸し出せる時間の業務知識「状態不変条件3」、「外の予定が届く」、BDD-SPACE-AVAILABILITY-014 → hostKnows
//   同「約束してよいか」 → noAddedDouble
//
// 捨てたもの：書いた順と届く順の違い（技術設計の「予定表の取り込み.qnt」で調べる）、清掃の時間（「新しく約束する時間.als」で調べる）、
// 届いた予定と求めが同時に確定すること（「時間の求めと外の予定の重なり.qnt」で調べる）、範囲が終わった予約。
module calendar_entry {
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
  action step = {
    nondet r = REQUESTS.oneOf()
    nondet e = TIMES.oneOf()
    any { arrive(e), hold(r), agree, release(r) }
  }

  // 押さえている求めごとに、最後に知らせた重なりが、いまの重なりと同じである。
  val hostKnows = s.held.forall(r => s.notified.get(r) == use(r).intersect(s.time))
  // 承認や同意で、外の予定と借りる人が同時に部屋にいる時間は増えない。
  val noAddedDouble = not(s.addedDouble)

  // 前件に届く例
  // 変更を待つ間に届いた予定が塞いでいる間は同意できず、予定が消えると同意できる。
  run agreeAfterRemovedTest =
    init.then(hold("a2")).then(arrive(Set(3))).then(arrive(Set())).then(agree).expect(s.held == Set("a2") and noAddedDouble)
  run cannotAgreeTest = init.then(hold("a2")).then(arrive(Set(3))).then(agree).fail()
  // BDD-SPACE-AVAILABILITY-014 を縮めた例：すでに約束した時間だけに予定が重なる変更を押さえ、その重なりを知らせる。
  run changedOverEntryTest = init.then(arrive(Set(2))).then(hold("a2")).expect(s.notified.get("a2") == Set(2))
}
