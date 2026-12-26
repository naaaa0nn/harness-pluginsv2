// 求め、手放し、外の予定、設定の変更が重なっても、別々の予約の範囲を重ねず、外の予定との重なりを見落とさないか（直す前）。
// 確かめる決まり、性質、前提、捨てたものは「時間の求めと外の予定の重なり.qnt」と同じである。そこから、条件を一つずつ外した形を並べる。
//
//   quint verify "時間の求めと外の予定の重なり_直す前.qnt" --backend=tlc --step=stepStaleHeld --invariants rangesDisjoint
//     → 違反。どちらも空いていると読み、別々の予約が重なる（BDD-SPACE-AVAILABILITY-018 の重なり）。
//   quint verify "時間の求めと外の予定の重なり_直す前.qnt" --backend=tlc --step=stepStaleHeld --invariants refusedOnlyForCause
//     → 違反。もう手放された時間なのに断る（BDD-SPACE-AVAILABILITY-022 の重なり）。
//   quint run "時間の求めと外の予定の重なり_直す前.qnt" --step=stepStaleEntry --invariant=overlapsNotified
//     → 違反。届いた外の予定を知らずに押さえ、だれにも知らせない（BDD-SPACE-AVAILABILITY-021 の重なり）。
//   quint run "時間の求めと外の予定の重なり_直す前.qnt" --step=stepStaleArrival --invariant=overlapsNotified
//     → 違反。外の予定が、確定した求めを知らずに残り、だれにも知らせない（BDD-SPACE-AVAILABILITY-020 の重なり）。
//   quint run "時間の求めと外の予定の重なり_直す前.qnt" --step=stepCurrentCleaning --invariant=cleaningAsOfAccept
//     → 違反。処理した時の設定で押さえる（BDD-SPACE-AVAILABILITY-024 の順）。
//   quint run "時間の求めと外の予定の重なり_直す前.qnt" --step=stepAnyOrder --invariant=releasedNotHeld
//     → 違反。手放す知らせを先に処理し、後から求めを押さえる（BDD-SPACE-AVAILABILITY-019 の順）。
module overlap_before {
  // 時間は、1から5の区切りで表す。a は申込み、c は a を延ばす求め、b は別の予約の申込みである。
  pure val REQUESTS: Set[str] = Set("a", "b", "c")
  pure def use(r: str): Set[int] = if (r == "a") Set(1, 2) else if (r == "b") Set(4) else Set(1, 2, 3)
  pure def last(r: str): int = if (r == "a") 2 else if (r == "b") 4 else 3
  pure def booking(r: str): str = if (r == "b") "B" else "A"
  pure def span(r: str, cleaning: int): Set[int] = use(r).union(if (cleaning == 1) Set(last(r) + 1) else Set())
  pure val ENTRY: Set[int] = Set(3, 4)   // 外の予定の時間

  type Item = { r: str, release: bool, cleaning: int }  // 求めか、手放す知らせ。受け付けた時の清掃の時間を添える
  // 判定に使う事実。held は、押さえていれば清掃の時間の長さ、いなければ -1
  type View = { held: str -> int, entry: bool }
  type State = {
    items: List[Item],            // 「予約の約束」が付けた番号の順
    processed: Set[int],          // 処理し終えた番号
    now: View,                    // 確定した記録
    cleaning: int,                // いまの設定
    reading: int -> Set[View],    // 判定を終え、確定を待つ番号が読んだ事実
    arriving: Set[View],          // 確定を待つ外の予定が読んだ事実
    notices: Set[str],            // 外の予定との重なりを知らせる義務が残っている求め
    lastAnswer: Set[(int, bool, View)] // 最後に答えた番号、答え、その時の記録
  }
  var s: State

  pure def start(c: int): State = {
    items: List(), processed: Set(), now: { held: REQUESTS.mapBy(_ => -1), entry: false }, cleaning: c,
    reading: 1.to(6).mapBy(_ => Set()), arriving: Set(),
    notices: Set(), lastAnswer: Set(),
  }
  action init = any { s' = start(0), s' = start(1) }
  pure def holds(v: View, r: str): bool = v.held.get(r) >= 0
  pure def taken(v: View, r: str): Set[int] = if (holds(v, r)) span(r, v.held.get(r)) else Set()
  def numberedAs(i: int): Item = s.items.nth(i - 1)
  def numbered(r: str, release: bool): bool = s.items.indices().exists(i => s.items[i].r == r and s.items[i].release == release)

  // 「予約の約束」が、受け付けた順に番号を付ける。延長は、a を押さえ、手放していないときだけ求める。
  action accept(r: str): bool = all {
    not(numbered(r, false)), r == "c" implies (holds(s.now, "a") and not(numbered("a", true))),
    s' = { ...s, items: s.items.append({ r: r, release: false, cleaning: s.cleaning }), lastAnswer: Set() },
  }
  // a だけを手放すのは、延長が成立したときである。延長を待つ間に予約を取り消せば、c も手放す。
  action giveUp(r: str): bool = all {
    numbered(r, false), not(numbered(r, true)),
    s' = { ...s, items: s.items.append({ r: r, release: true, cleaning: 0 }), lastAnswer: Set() },
  }
  // 押さえられるか
  pure def newly(r: str, cleaning: int, v: View): Set[int] =
    if (r == "c") (use("c").exclude(use("a"))).union(span("c", cleaning).exclude(use("c")).exclude(taken(v, "a")))
    else span(r, cleaning)
  pure def freeOfOthers(r: str, cleaning: int, v: View): bool =
    REQUESTS.forall(q => booking(q) != booking(r) implies taken(v, q).intersect(span(r, cleaning)) == Set())
  pure def possible(r: str, cleaning: int, v: View): bool = and {
    freeOfOthers(r, cleaning, v), v.entry implies newly(r, cleaning, v).intersect(ENTRY) == Set(),
  }
  pure def overlapping(v: View): Set[str] = REQUESTS.filter(r => taken(v, r).intersect(ENTRY) != Set())

  // 番号 i を、事実 v と清掃の時間 c で判定して確定する。
  def settled(i: int, v: View, c: int): State = {
    val it = numberedAs(i)
    val ok = not(it.release) and possible(it.r, c, v)
    val now = if (it.release) { ...s.now, held: s.now.held.set(it.r, -1) } else if (ok) { ...s.now, held: s.now.held.set(it.r, c) } else s.now
    { ...s, processed: s.processed.union(Set(i)), now: now, reading: s.reading.set(i, Set()),
      notices: if (ok and v.entry and span(it.r, c).intersect(ENTRY) != Set()) s.notices.union(Set(it.r)) else s.notices,
      lastAnswer: if (it.release) Set() else Set((i, ok, s.now)) }
  }
  // 前の番号をすべて処理し終えていて、まだ処理していない番号
  def turn(i: int): bool = and { i <= s.items.length(), not(i.in(s.processed)), 1.to(i - 1).subseteq(s.processed) }
  action changeCleaning: bool = s' = { ...s, cleaning: 1 - s.cleaning, lastAnswer: Set() }
  def arrived(v: View): State = { ...s, now: { ...s.now, entry: true }, notices: overlapping(v), lastAnswer: Set() }
  action stutter = s' = s
  action step = stepStaleHeld

  action read(i: int): bool = all {
    i <= s.items.length(), not(i.in(s.processed)), s.reading.get(i) == Set(), s' = { ...s, reading: s.reading.set(i, Set(s.now)), lastAnswer: Set() },
  }
  action confirm(i: int): bool = all { turn(i), s' = settled(i, s.now, numberedAs(i).cleaning) }
  action entryArrives: bool = all { not(s.now.entry), s' = arrived(s.now) }

  // 案1：押さえている求めだけを、読んだ時の値で判定する。
  action confirmStaleHeld(i: int): bool = all {
    turn(i), nondet old = s.reading.get(i).oneOf()
    s' = settled(i, { ...s.now, held: old.held }, numberedAs(i).cleaning),
  }
  action stepStaleHeld = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    any { accept(r), giveUp(r), read(i), confirmStaleHeld(i), entryArrives, changeCleaning, stutter }
  }
  // 案2：外の予定だけを、読んだ時の値で判定する。
  action confirmStaleEntry(i: int): bool = all {
    turn(i), nondet old = s.reading.get(i).oneOf()
    s' = { ...settled(i, { ...s.now, entry: old.entry }, numberedAs(i).cleaning), lastAnswer: Set() },
  }
  action stepStaleEntry = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    any { accept(r), giveUp(r), read(i), confirmStaleEntry(i), entryArrives, changeCleaning, stutter }
  }
  // 案3：外の予定が届いた時に、重なる求めを、読んだ時の値で決める。
  action readForEntry: bool = all { not(s.now.entry), s.arriving == Set(), s' = { ...s, arriving: Set(s.now), lastAnswer: Set() } }
  action entryArrivesStale: bool = all {
    not(s.now.entry), nondet old = s.arriving.oneOf()
    s' = arrived(old),
  }
  action stepStaleArrival = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    any { accept(r), giveUp(r), readForEntry, confirm(i), entryArrivesStale, changeCleaning, stutter }
  }
  // 案4：受け付けた時ではなく、処理した時の清掃の時間を使う。
  action confirmCurrentCleaning(i: int): bool = all { turn(i), s' = settled(i, s.now, s.cleaning) }
  action stepCurrentCleaning = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    any { accept(r), giveUp(r), confirmCurrentCleaning(i), entryArrives, changeCleaning, stutter }
  }
  // 案5：番号の順を待たずに処理する。
  action confirmAnyOrder(i: int): bool = all {
    i <= s.items.length(), not(i.in(s.processed)), s' = settled(i, s.now, numberedAs(i).cleaning),
  }
  action stepAnyOrder = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    any { accept(r), giveUp(r), confirmAnyOrder(i), entryArrives, changeCleaning, stutter }
  }

  // 別々の予約の範囲は、重ならない。
  val rangesDisjoint = tuples(REQUESTS, REQUESTS).forall(p =>
    booking(p._1) != booking(p._2) implies taken(s.now, p._1).intersect(taken(s.now, p._2)) == Set())
  // 手放す知らせを処理した求めは、押さえていない。
  val releasedNotHeld = s.processed.forall(i => numberedAs(i).release implies not(holds(s.now, numberedAs(i).r)))
  // 外の予定と重なる求めには、知らせる義務が残っている。
  val overlapsNotified = s.now.entry implies overlapping(s.now).subseteq(s.notices)
  // 断ったのは、答えた時に、断る理由が本当にあったときだけである。
  val refusedOnlyForCause = s.lastAnswer.forall(a => not(a._2) implies not(possible(numberedAs(a._1).r, numberedAs(a._1).cleaning, a._3)))
  // 清掃の時間は、求めを受け付けた時の設定の長さである。
  val cleaningAsOfAccept = s.lastAnswer.forall(a => a._2 implies s.now.held.get(numberedAs(a._1).r) == numberedAs(a._1).cleaning)
}
