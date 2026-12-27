// 外の予定の書き換えが入れ替わって届いても、貸す人が重なりを知り、重なると分かっている約束を増やさないか（条件を外したもの）。
// 性質、前提、捨てたものは「外の予定の書き換えと答え.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module calendar_entry_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = {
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

  // 書いた順ではなく、届いた順の新しい方を使う。
  action arriveAny(n: int): bool = all {
    n <= s.written.length(), n > s.refetched, s' = told(using({ ...s, known: larger(s.known, n) }, n, content(s, n))),
  }
  action stepArrivalOrder = {
    nondet r = REQUESTS.oneOf()
    nondet n = 1.to(4).oneOf()
    nondet e = TIMES.oneOf()
    any { write(e), arriveAny(n), refetch, look, answer, hold(r), agree, release(r), stutter }
  }
  // 時間が変わっても、塞がないという答えを残す。
  action arriveKeepingAnswer(n: int): bool = all {
    n <= s.written.length(), n > s.current, n > s.refetched,
    s' = told({ ...using({ ...s, known: larger(s.known, n) }, n, content(s, n)), answeredFor: s.answeredFor }),
  }
  action stepAnswerStays = {
    nondet r = REQUESTS.oneOf()
    nondet n = 1.to(4).oneOf()
    nondet e = TIMES.oneOf()
    any { write(e), arriveKeepingAnswer(n), look, answer, hold(r), agree, release(r), stutter }
  }
  // 見ていた時間と、いまの時間を比べずに答えを受け付ける。
  action answerUnchecked: bool = {
    nondet seen = s.looking.oneOf()
    s' = told({ ...s, looking: Set(), answeredFor: Set(seen) })
  }
  action stepAnswerUnchecked = {
    nondet r = REQUESTS.oneOf()
    nondet n = 1.to(4).oneOf()
    nondet e = TIMES.oneOf()
    any { write(e), arrive(n), refetch, look, answerUnchecked, hold(r), agree, release(r), stutter }
  }
  // 使う時に、重なりを知らせるかどうかを変える。
  def arrivedAs(n: int): State = {
    val t = { ...s, known: larger(s.known, n) }
    if (n > s.current and n > s.refetched) using(t, n, content(s, n)) else t
  }
  // 初めて届いた時だけ、重なりを知らせる。
  action arriveNotifyingOnce(n: int): bool = all { n <= s.written.length(), s' = if (s.current == 0) told(arrivedAs(n)) else arrivedAs(n) }
  action stepNotifyFirstOnly = {
    nondet r = REQUESTS.oneOf()
    nondet n = 1.to(4).oneOf()
    nondet e = TIMES.oneOf()
    any { write(e), arriveNotifyingOnce(n), look, answer, hold(r), agree, release(r), stutter }
  }
  // 重なりが無くなったことは知らせない。
  action arriveNoEnd(n: int): bool = all {
    n <= s.written.length(), val t = arrivedAs(n) val o = overlapIn(t)
    s' = { ...t, notified: REQUESTS.mapBy(q => if (o.get(q) == Set()) s.notified.get(q) else o.get(q)) },
  }
  action stepNoEndNotice = {
    nondet r = REQUESTS.oneOf()
    nondet n = 1.to(4).oneOf()
    nondet e = TIMES.oneOf()
    any { write(e), arriveNoEnd(n), look, answer, hold(r), agree, release(r), stutter }
  }
  // 塞がないという答えで重なりが変わったことを知らせない。
  action answerSilently: bool = {
    nondet seen = s.looking.oneOf()
    s' = { ...s, looking: Set(), answeredFor: if (seen == s.time) Set(seen) else s.answeredFor }
  }
  action stepAnswerSilently = {
    nondet r = REQUESTS.oneOf()
    nondet n = 1.to(4).oneOf()
    nondet e = TIMES.oneOf()
    any { write(e), arrive(n), refetch, look, answerSilently, hold(r), agree, release(r), stutter }
  }
  // すでに約束した時間に外の予定が重なる変更を押さえた時に、その重なりを知らせない。
  action holdSilently(r: str): bool = all { canHold(s, r), s' = { ...s, held: s.held.union(Set(r)) } }
  action stepHoldSilently = {
    nondet r = REQUESTS.oneOf()
    nondet n = 1.to(4).oneOf()
    nondet e = TIMES.oneOf()
    any { write(e), arrive(n), refetch, look, answer, holdSilently(r), agree, release(r), stutter }
  }
  // 同意を受け付ける時に、外の予定を確かめない。
  action agreeUnchecked: bool = all { Set("a1", "a2").subseteq(s.held), s' = agreed }
  action stepAgreeUnchecked = {
    nondet r = REQUESTS.oneOf()
    nondet n = 1.to(4).oneOf()
    nondet e = TIMES.oneOf()
    any { write(e), arrive(n), refetch, look, answer, hold(r), agreeUnchecked, release(r), stutter }
  }
  // 取り直して載っていない予定を、消えたとみなさない。
  action refetchListedOnly: bool = {
    val last = s.written.length()
    val t = { ...s, refetched: last }
    s' = if (content(s, last) == Set()) t else told(using(t, last, content(s, last)))
  }
  action stepRefetchListedOnly = {
    nondet r = REQUESTS.oneOf()
    nondet n = 1.to(4).oneOf()
    nondet e = TIMES.oneOf()
    any { write(e), arrive(n), refetchListedOnly, look, answer, hold(r), agree, release(r), stutter }
  }
  // 取り直しより前の書き換えでも、番号が大きければ使う。
  action arriveAfterRefetch(n: int): bool = all {
    n <= s.written.length(), val t = { ...s, known: larger(s.known, n) }
    s' = if (n > s.current) told(using(t, n, content(s, n))) else t,
  }
  action stepOldAfterRefetch = {
    nondet r = REQUESTS.oneOf()
    nondet n = 1.to(4).oneOf()
    nondet e = TIMES.oneOf()
    any { write(e), arriveAfterRefetch(n), refetch, look, answer, hold(r), agree, release(r), stutter }
  }
  // 取り直して消えた予定に、次の番号を付けない。
  action refetchSameNumber: bool = {
    val last = s.written.length()
    val t = { ...s, refetched: last }
    s' = if (content(s, last) == Set()) told(using(t, s.current, Set())) else told(using(t, last, content(s, last)))
  }
  action stepRefetchSameNumber = {
    nondet r = REQUESTS.oneOf()
    nondet n = 1.to(4).oneOf()
    nondet e = TIMES.oneOf()
    any { write(e), arrive(n), refetchSameNumber, look, answer, hold(r), agree, release(r), stutter }
  }
}
