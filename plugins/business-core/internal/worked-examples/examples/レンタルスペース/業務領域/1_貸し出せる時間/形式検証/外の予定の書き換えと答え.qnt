// 外の予定の書き換えが入れ替わって届いても、貸す人が重なりを知り、重なると分かっている約束を増やさないか。
// 確かめる決まりと性質：
//   貸し出せる時間の業務知識「出来事の順序」、BDD-SPACE-AVAILABILITY-015、026、029、030、031 → latestUsed
//   同「状態不変条件3」、BDD-SPACE-AVAILABILITY-004、011、012、014 → hostKnows
//   同「塞いでいる時間」「予定で塞がないと答える」、BDD-SPACE-AVAILABILITY-012、025 → answerFitsTime
//   同「約束してよいか」、BDD-SPACE-AVAILABILITY-010、011 → noAddedDouble
//
// 貸す人は、一つの予定を四度まで書き換える。書き換えは、どの順でも、何度でも届き、届かないこともある。
// 運営は、いつでも、予定表にある予定をすべて取り直せる。
// 貸す人が答えることは、「見る」と「答える」の二歩に分け、間に書き換えが届くようにする。
//
// 捨てたもの：清掃の時間（「新しく約束する時間.als」で調べる）、届いた書き換えと求めが同時に確定すること
// （「時間の求めと外の予定の重なり.qnt」で調べる）、範囲が終わった予約。
module calendar_entry {
  // 時間は、1から3の区切りで表す。a1 は予約Aの元の求め、a2 はその変更、b1 は予約Bの申込みである。
  pure val REQUESTS: Set[str] = Set("a1", "a2", "b1")
  pure def use(r: str): Set[int] = if (r == "a1") Set(1, 2) else if (r == "a2") Set(2, 3) else Set(3)
  pure def booking(r: str): str = if (r == "b1") "B" else "A"
  pure val TIMES: Set[Set[int]] = Set(Set(), Set(2), Set(3))

  type State = {
    written: List[Set[int]],      // 貸す人が書いた順の、予定の時間。空の集まりは、予定を消した
    known: int,                   // 届いた中で最も新しい書き換えの番号（検査のための記録）
    refetched: int,               // 最後に取り直した時までに書かれていた書き換えの数
    current: int,                 // いま使っている書き換えの番号。0は、まだ届いていない
    time: Set[int],               // いま使っている予定の時間
    answeredFor: Set[Set[int]],   // 塞がないと答えた時に、貸す人が見ていた時間。空なら、答えていない
    looking: Set[Set[int]],       // 貸す人が予定を見て、答えようとしている時間
    held: Set[str],               // 押さえている求め
    notified: str -> Set[int],    // 求めごとの、最後に知らせた重なりの時間。一度も知らせていなければ空
    addedDouble: bool,            // 重なると分かっている約束を増やした（検査のための記録）
  }
  var s: State

  action init = s' = {
    written: List(), known: 0, refetched: 0, current: 0, time: Set(), answeredFor: Set(), looking: Set(),
    held: Set("a1"), notified: REQUESTS.mapBy(_ => Set()), addedDouble: false,
  }
  pure def content(t: State, n: int): Set[int] = if (n == 0) Set() else t.written.nth(n - 1)
  pure def larger(a: int, b: int): int = if (a > b) a else b
  pure def blockingIn(t: State): Set[int] = if (t.answeredFor != Set()) Set() else t.time
  // 押さえている求めごとの、いまの重なり
  pure def overlapIn(t: State): str -> Set[int] =
    REQUESTS.mapBy(r => if (r.in(t.held)) use(r).intersect(blockingIn(t)) else Set())
  // 重なりが変わった求めごとに、いまの重なりを知らせる。無くなったことも知らせる。
  pure def told(t: State): State = { ...t, notified: overlapIn(t) }
  // 番号 n の書き換えを、時間 e で使う。時間が変われば、答えは効かなくなる。
  pure def using(t: State, n: int, e: Set[int]): State =
    { ...t, current: n, time: e, answeredFor: if (e != t.time) Set() else t.answeredFor }

  action write(e: Set[int]): bool = all { s.written.length() < 4, s' = { ...s, written: s.written.append(e) } }
  // 書いた順と違う順でも、何度でも届く。古い書き換えと、取り直しより前の書き換えは、使わない。
  action arrive(n: int): bool = all {
    n <= s.written.length(),
    val t = { ...s, known: larger(s.known, n) }
    s' = if (n > s.current and n > s.refetched) told(using(t, n, content(s, n))) else t,
  }
  // すべての予定を取り直す。載っていなければ、消えたとみなし、使っている番号の次の番号を付ける。
  action refetch: bool = {
    val last = s.written.length()
    val t = { ...s, refetched: last }
    s' = if (content(s, last) == Set()) { if (s.time == Set()) t else told(using(t, s.current + 1, Set())) }
         else told(using(t, last, content(s, last)))
  }
  action look: bool = all { blockingIn(s) != Set(), s' = { ...s, looking: Set(blockingIn(s)) } }
  // 見ていた時間と、いまの時間が違えば断る。
  action answer: bool = {
    nondet seen = s.looking.oneOf()
    s' = told({ ...s, looking: Set(), answeredFor: if (seen == s.time) Set(seen) else s.answeredFor })
  }
  pure def newly(t: State, r: str): Set[int] = if (r == "a2" and "a1".in(t.held)) use("a2").exclude(use("a1")) else use(r)
  pure def canHold(t: State, r: str): bool = and {
    not(r.in(t.held)), r == "a2" implies "a1".in(t.held),
    t.held.forall(q => booking(q) != booking(r) implies use(q).intersect(use(r)) == Set()),
    newly(t, r).intersect(blockingIn(t)) == Set(),
  }
  action hold(r: str): bool = all { canHold(s, r), s' = told({ ...s, held: s.held.union(Set(r)) }) }
  // 変更への同意。最後の重なりの知らせが届いているとして、約束してよければ、a1 を手放して a2 だけを残す。
  def agreed: State = { ...s, held: s.held.exclude(Set("a1")), notified: s.notified.set("a1", Set()),
    addedDouble: s.addedDouble or use("a2").intersect(blockingIn(s)).size() > use("a1").intersect(blockingIn(s)).size() }
  action agree: bool = all {
    Set("a1", "a2").subseteq(s.held), newly(s, "a2").intersect(blockingIn(s)) == Set(), s' = agreed,
  }
  action release(r: str): bool = all { r.in(s.held), s' = { ...s, held: s.held.exclude(Set(r)), notified: s.notified.set(r, Set()) } }
  action stutter = s' = s
  action step = {
    nondet r = REQUESTS.oneOf()
    nondet n = 1.to(4).oneOf()
    nondet e = TIMES.oneOf()
    any { write(e), arrive(n), refetch, look, answer, hold(r), agree, release(r), stutter }
  }

  def blocking: Set[int] = blockingIn(s)
  // 届いた書き換えと取り直しのうち、最も新しいものの時間を使っている。
  val latestUsed = s.time == content(s, larger(s.known, s.refetched))
  // 押さえている求めごとに、最後に知らせた重なりが、いまの重なりと同じである。
  val hostKnows = s.held.forall(r => s.notified.get(r) == use(r).intersect(blocking))
  // 塞がないという答えは、貸す人が見た時間のまま変わっていない予定にだけ効く。
  val answerFitsTime = s.answeredFor.forall(t => t == s.time)
  // 承認や同意で、外の予定と借りる人が同時に部屋にいる時間は増えない。
  val noAddedDouble = not(s.addedDouble)

  // 前件に届く例
  // BDD-SPACE-AVAILABILITY-010、011 を縮めた例：変更を待つ間に届いた予定が、塞いでいる間は同意できず、塞がないと答えると同意できる。
  run blockedUntilAnsweredTest =
    init.then(hold("a2")).then(write(Set(3))).then(arrive(1)).then(all { newly(s, "a2").intersect(blockingIn(s)) == Set(3), look })
      .then(answer).then(agree).expect(s.held == Set("a2") and noAddedDouble)
  run cannotAgreeTest = init.then(hold("a2")).then(write(Set(3))).then(arrive(1)).then(agree).fail()
  // BDD-SPACE-AVAILABILITY-012 を縮めた例：塞がないと答えた予定の時間が変わると、もう一度塞ぎ、重なりを知らせる。
  run blocksAgainTest =
    init.then(write(Set(3))).then(arrive(1)).then(look).then(answer).then(write(Set(2))).then(arrive(2))
      .expect(blocking == Set(2) and s.notified.get("a1") == Set(2))
  // BDD-SPACE-AVAILABILITY-015 を縮めた例：2番目の書き換えが先に届き、1番目が後から届く。
  run olderArrivesLaterTest =
    init.then(write(Set(2))).then(write(Set(3))).then(arrive(2)).then(arrive(1)).expect(s.current == 2 and blocking == Set(3))
  // BDD-SPACE-AVAILABILITY-025 を縮めた例：見た後に時間が変わると、答えは断られる。
  run answerAfterChangeTest =
    init.then(write(Set(3))).then(arrive(1)).then(look).then(write(Set(2))).then(arrive(2)).then(answer).expect(blocking == Set(2))
  // BDD-SPACE-AVAILABILITY-014 を縮めた例：すでに約束した時間だけに予定が重なる変更を押さえ、その重なりを知らせる。
  run changedOverEntryTest =
    init.then(write(Set(2))).then(arrive(1)).then(hold("a2")).expect(s.notified.get("a2") == Set(2))
  // BDD-SPACE-AVAILABILITY-029、031 を縮めた例：取り直して消えた予定は、取り直しより前の書き換えが後から届いても戻らない。
  run refetchedThenOldTest =
    init.then(write(Set(2))).then(arrive(1)).then(write(Set(3))).then(write(Set(2))).then(write(Set())).then(refetch)
      .then(arrive(3)).expect(blocking == Set() and s.notified.get("a1") == Set())
}
