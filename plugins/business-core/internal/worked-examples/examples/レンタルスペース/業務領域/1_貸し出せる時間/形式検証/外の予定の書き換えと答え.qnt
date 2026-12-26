// 外の予定の書き換えが入れ替わって届いても、貸す人が重なりを知り、重なると分かっている約束を増やさないか（直した後）。
// 確かめる決まりと性質：
//   貸し出せる時間の業務知識「出来事の順序」、BDD-SPACE-AVAILABILITY-015、026 → latestUsed
//   同「状態不変条件3」、BDD-SPACE-AVAILABILITY-004、012 → hostKnows
//   同「塞いでいる時間」「予定で塞がないと答える」、BDD-SPACE-AVAILABILITY-012、025 → answerFitsTime
//   同「約束してよいか」、BDD-SPACE-AVAILABILITY-010、011 → noAddedDouble
//
// 貸す人は、一つの予定を三度まで書き換える。書き換えは、どの順でも、何度でも届き、届かないこともある。
// 貸す人が答えることは、「見る」と「答える」の二歩に分け、間に書き換えが届くようにする。
//
// 捨てたもの：清掃の時間（「新しく約束する時間.als」で調べる）、届いた書き換えと求めが同時に確定すること
// （「時間の求めと外の予定の重なり.qnt」で調べる）、範囲が終わった予約。
//
//   quint verify "外の予定の書き換えと答え.qnt" --backend=tlc --invariants latestUsed hostKnows answerFitsTime noAddedDouble → 違反なし
//   quint test "外の予定の書き換えと答え.qnt" → 前件に届く例
module calendar_entry {
  // 時間は、1から3の区切りで表す。a1 は予約Aの元の求め、a2 はその変更、b1 は予約Bの申込みである。
  pure val REQUESTS: Set[str] = Set("a1", "a2", "b1")
  pure def use(r: str): Set[int] = if (r == "a1") Set(1, 2) else if (r == "a2") Set(2, 3) else Set(3)
  pure def booking(r: str): str = if (r == "b1") "B" else "A"

  type State = {
    written: List[Set[int]],      // 貸す人が書いた順の、予定の時間。空の集まりは、予定を消した
    arrived: Set[int],            // 届いた書き換えの番号
    current: int,                 // いま使っている書き換えの番号。0は、まだ届いていない
    answeredFor: Set[Set[int]],   // 塞がないと答えた時に、貸す人が見ていた時間。空なら、答えていない
    looking: Set[Set[int]],       // 貸す人が予定を見て、答えようとしている時間
    held: Set[str],               // 押さえている求め
    notified: Set[str],           // いまの時間での重なりを知らせた予約
    addedDouble: bool,            // 重なると分かっている約束を増やした（検査のための記録）
  }
  var s: State

  action init = s' = {
    written: List(), arrived: Set(), current: 0, answeredFor: Set(), looking: Set(), held: Set("a1"), notified: Set(), addedDouble: false,
  }
  pure def timeOf(t: State, n: int): Set[int] = if (n == 0) Set() else t.written.nth(n - 1)
  pure def blockingIn(t: State): Set[int] = if (t.answeredFor != Set()) Set() else timeOf(t, t.current)
  pure def overlapping(t: State, time: Set[int]): Set[str] =
    t.held.filter(r => use(r).intersect(time) != Set()).map(r => booking(r))
  // 書き換え n を、いまの中身にする。時間が変われば、答えは効かなくなり、重なる予約ごとに知らせ直す。
  pure def using(t: State, n: int): State = {
    val changed = timeOf(t, n) != timeOf(t, t.current)
    val used = { ...t, current: n, arrived: t.arrived.union(Set(n)), answeredFor: if (changed) Set() else t.answeredFor }
    { ...used, notified: if (changed) overlapping(used, blockingIn(used)) else t.notified }
  }

  action write(time: Set[int]): bool = all { s.written.length() < 3, s' = { ...s, written: s.written.append(time) } }
  // 書いた順と違う順でも、何度でも届く。古い書き換えは、使わない。
  action arrive(n: int): bool = all {
    n <= s.written.length(), s' = if (n > s.current) using(s, n) else { ...s, arrived: s.arrived.union(Set(n)) },
  }
  action look: bool = all { blockingIn(s) != Set(), s' = { ...s, looking: Set(blockingIn(s)) } }
  // 見ていた時間と、いまの時間が違えば断る。
  action answer: bool = {
    nondet seen = s.looking.oneOf()
    s' = { ...s, looking: Set(), answeredFor: if (seen == timeOf(s, s.current)) Set(seen) else s.answeredFor }
  }
  pure def newly(t: State, r: str): Set[int] = if (r == "a2" and "a1".in(t.held)) use("a2").exclude(use("a1")) else use(r)
  action hold(r: str): bool = all {
    not(r.in(s.held)), r == "a2" implies "a1".in(s.held),
    s.held.forall(q => booking(q) != booking(r) implies use(q).intersect(use(r)) == Set()),
    newly(s, r).intersect(blockingIn(s)) == Set(),
    s' = { ...s, held: s.held.union(Set(r)) },
  }
  // 変更への同意。最後の重なりの知らせが届いているとして、約束してよければ、a1 を手放して a2 だけを残す。
  def agreed: State = { ...s, held: s.held.exclude(Set("a1")),
    addedDouble: s.addedDouble or use("a2").intersect(blockingIn(s)).size() > use("a1").intersect(blockingIn(s)).size() }
  action agree: bool = all {
    Set("a1", "a2").subseteq(s.held), newly(s, "a2").intersect(blockingIn(s)) == Set(), s' = agreed,
  }
  action release(r: str): bool = all { r.in(s.held), s' = { ...s, held: s.held.exclude(Set(r)) } }
  action stutter = s' = s
  action step = {
    nondet r = REQUESTS.oneOf()
    nondet n = Set(1, 2, 3).oneOf()
    nondet time = Set(Set(), Set(2), Set(3)).oneOf()
    any { write(time), arrive(n), look, answer, hold(r), agree, release(r), stutter }
  }

  def blocking: Set[int] = blockingIn(s)
  // 届いた書き換えのうち、最も新しいものを使っている。
  val latestUsed = s.arrived.forall(n => n <= s.current)
  // 塞いでいる外の予定と重なる予約は、貸す人に知らせてある。
  val hostKnows = blocking != Set() implies overlapping(s, blocking).subseteq(s.notified)
  // 塞がないという答えは、貸す人が見た時間のまま変わっていない予定にだけ効く。
  val answerFitsTime = s.answeredFor.forall(t => t == timeOf(s, s.current))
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
      .expect(blocking == Set(2) and s.notified == Set("A"))
  // BDD-SPACE-AVAILABILITY-015 を縮めた例：2番目の書き換えが先に届き、1番目が後から届く。
  run olderArrivesLaterTest =
    init.then(write(Set(2))).then(write(Set(3))).then(arrive(2)).then(arrive(1)).expect(s.current == 2 and blocking == Set(3))
  // BDD-SPACE-AVAILABILITY-025 を縮めた例：見た後に時間が変わると、答えは断られる。
  run answerAfterChangeTest =
    init.then(write(Set(3))).then(arrive(1)).then(look).then(write(Set(2))).then(arrive(2)).then(answer).expect(blocking == Set(2))
}
