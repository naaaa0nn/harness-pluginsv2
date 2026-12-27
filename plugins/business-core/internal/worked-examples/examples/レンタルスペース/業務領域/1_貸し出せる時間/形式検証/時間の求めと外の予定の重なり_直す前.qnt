// 求め、手放し、外の予定、設定の変更が重なっても、別々の予約の範囲を重ねず、外の予定との重なりを見落とさないか（条件を外したもの）。
// 性質、前提、捨てたものは「時間の求めと外の予定の重なり.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
// 読んだ後に確定する形を試すので、読んだ事実を reading と arriving に残す。
module overlap_before {
  // 時間は、1から5の区切りで表す。a は申込み、c は a を延ばす求め、b は別の予約の申込みである。
  pure val REQUESTS: Set[str] = Set("a", "b", "c")
  pure def use(r: str): Set[int] = if (r == "a") Set(1, 2) else if (r == "b") Set(4) else Set(1, 2, 3)
  pure def last(r: str): int = if (r == "a") 2 else if (r == "b") 4 else 3
  pure def booking(r: str): str = if (r == "b") "B" else "A"
  pure def span(r: str, cleaning: int): Set[int] = use(r).union(if (cleaning == 1) Set(last(r) + 1) else Set())
  // 外の予定の時間。Set(2) は a と c がすでに約束した時間だけに、Set(3, 4) は a の清掃と、b と c の新しい時間に重なる。
  pure val ENTRIES: Set[Set[int]] = Set(Set(2), Set(3, 4))

  type Item = { r: str, release: bool, cleaning: int }  // 求めか、手放す知らせ。受け付けた時の清掃の時間を添える
  // 判定に使う事実。held は、押さえていれば清掃の時間の長さ、いなければ -1。entry は塞いでいる外の予定の時間
  type View = { held: str -> int, entry: Set[int] }
  type State = {
    items: List[Item],            // 「予約の約束」が付けた番号の順
    processed: Set[int],          // 処理し終えた番号
    now: View,                    // 確定した記録
    cleaning: int,                // いまの設定
    reading: int -> Set[View],    // 判定を終え、確定を待つ番号が読んだ事実
    arriving: Set[View],          // 確定を待つ外の予定が読んだ事実
    came: Set[int],               // 予定表から届いた外の予定の時間（検査のための記録）
    told: Set[str],               // 「押さえた」と答えた求め（検査のための記録）
    refused: Set[str],            // 「断った」と答えた求め（検査のための記録）
    notices: Set[str],            // 外の予定との重なりを知らせる義務が残っている求め
    lastAnswer: Set[(int, bool, View)] // 最後に答えた番号、答え、その時の記録
  }
  var s: State

  pure def start(c: int): State = {
    items: List(), processed: Set(), now: { held: REQUESTS.mapBy(_ => -1), entry: Set() }, cleaning: c,
    reading: 1.to(6).mapBy(_ => Set()), arriving: Set(), came: Set(), told: Set(), refused: Set(), notices: Set(), lastAnswer: Set(),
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
    freeOfOthers(r, cleaning, v), newly(r, cleaning, v).intersect(v.entry) == Set(),
  }
  pure def overlapping(v: View): Set[str] = REQUESTS.filter(r => taken(v, r).intersect(v.entry) != Set())

  // 番号 i を、事実 v と清掃の時間 c で判定して確定する。
  def settled(i: int, v: View, c: int): State = {
    val it = numberedAs(i)
    val ok = not(it.release) and possible(it.r, c, v)
    val now = if (it.release) { ...s.now, held: s.now.held.set(it.r, -1) } else if (ok) { ...s.now, held: s.now.held.set(it.r, c) } else s.now
    { ...s, processed: s.processed.union(Set(i)), now: now, reading: s.reading.set(i, Set()),
      told: if (ok) s.told.union(Set(it.r)) else s.told,
      refused: if (ok or it.release) s.refused else s.refused.union(Set(it.r)),
      notices: if (ok and span(it.r, c).intersect(v.entry) != Set()) s.notices.union(Set(it.r)) else s.notices,
      lastAnswer: if (it.release) Set() else Set((i, ok, s.now)) }
  }
  // 前の番号をすべて処理し終えていて、まだ処理していない番号
  def turn(i: int): bool = and { i <= s.items.length(), not(i.in(s.processed)), 1.to(i - 1).subseteq(s.processed) }
  action changeCleaning: bool = s' = { ...s, cleaning: 1 - s.cleaning, lastAnswer: Set() }
  // 事実 v を読んだ外の予定が、時間 e で塞ぐ。
  def arrived(v: View, e: Set[int]): State =
    { ...s, now: { ...s.now, entry: e }, came: e, notices: overlapping({ ...v, entry: e }), lastAnswer: Set() }
  action stutter = s' = s
  action confirm(i: int): bool = all { turn(i), s' = settled(i, s.now, numberedAs(i).cleaning) }
  action entryArrives(e: Set[int]): bool = all { s.came == Set(), s' = arrived(s.now, e) }
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), confirm(i), entryArrives(e), changeCleaning, stutter }
  }

  // 別々の予約の範囲は、重ならない。
  val rangesDisjoint = tuples(REQUESTS, REQUESTS).forall(p =>
    booking(p._1) != booking(p._2) implies taken(s.now, p._1).intersect(taken(s.now, p._2)) == Set())
  // 手放す知らせを処理した求めは、押さえていない。
  val releasedNotHeld = s.processed.forall(i => numberedAs(i).release implies not(holds(s.now, numberedAs(i).r)))
  // 外の予定と重なる求めには、知らせる義務が残っている。
  val overlapsNotified = overlapping(s.now).subseteq(s.notices)
  // 「押さえた」と答えた求めは、手放す知らせを処理するまで押さえている。
  val heldUntilReleased = s.told.forall(r => holds(s.now, r) or s.processed.exists(i => numberedAs(i).r == r and numberedAs(i).release))
  // 断った求めは、後から時間が空いても押さえない。
  val refusedStays = s.refused.forall(r => not(holds(s.now, r)))
  // 外の予定が届いた後に押さえた求めは、新しく約束する時間が、その予定と重ならない。
  val noneAfterArrival = s.lastAnswer.forall(a => a._2 implies newly(numberedAs(a._1).r, numberedAs(a._1).cleaning, a._3).intersect(s.came) == Set())
  // 断ったのは、答えた時に、断る理由が本当にあったときだけである。
  val refusedOnlyForCause = s.lastAnswer.forall(a => not(a._2) implies not(possible(numberedAs(a._1).r, numberedAs(a._1).cleaning, a._3)))
  // 清掃の時間は、求めを受け付けた時の設定の長さである。
  val cleaningAsOfAccept = s.lastAnswer.forall(a => a._2 implies s.now.held.get(numberedAs(a._1).r) == numberedAs(a._1).cleaning)

  action read(i: int): bool = all {
    i <= s.items.length(), not(i.in(s.processed)), s.reading.get(i) == Set(), s' = { ...s, reading: s.reading.set(i, Set(s.now)), lastAnswer: Set() },
  }
  // 確定する時に、押さえている求めを読み直さない。
  action confirmStaleHeld(i: int): bool = all {
    turn(i), nondet old = s.reading.get(i).oneOf()
    s' = settled(i, { ...s.now, held: old.held }, numberedAs(i).cleaning),
  }
  action stepStaleHeld = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), read(i), confirmStaleHeld(i), entryArrives(e), changeCleaning, stutter }
  }
  // 確定する時に、外の予定を読み直さない。
  action confirmStaleEntry(i: int): bool = all {
    turn(i), nondet old = s.reading.get(i).oneOf()
    s' = settled(i, { ...s.now, entry: old.entry }, numberedAs(i).cleaning),
  }
  action stepStaleEntry = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), read(i), confirmStaleEntry(i), entryArrives(e), changeCleaning, stutter }
  }
  // 外の予定が確定する時に、押さえている求めを読み直さない。
  action readForEntry: bool = all { s.came == Set(), s.arriving == Set(), s' = { ...s, arriving: Set(s.now), lastAnswer: Set() } }
  action entryArrivesStale(e: Set[int]): bool = all {
    s.came == Set(), nondet old = s.arriving.oneOf()
    s' = arrived(old, e),
  }
  action stepStaleArrival = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), readForEntry, confirm(i), entryArrivesStale(e), changeCleaning, stutter }
  }
  // 受け付けた時ではなく、処理した時の清掃の時間を使う。
  action confirmCurrentCleaning(i: int): bool = all { turn(i), s' = settled(i, s.now, s.cleaning) }
  action stepCurrentCleaning = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), confirmCurrentCleaning(i), entryArrives(e), changeCleaning, stutter }
  }
  // 番号の順を待たずに処理する。
  action confirmAnyOrder(i: int): bool = all {
    i <= s.items.length(), not(i.in(s.processed)), s' = settled(i, s.now, numberedAs(i).cleaning),
  }
  action stepAnyOrder = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), confirmAnyOrder(i), entryArrives(e), changeCleaning, stutter }
  }

  // 番号 i の求めを、押さえるか断るかを ok に任せて確定する。
  def answeredAs(i: int, ok: bool): State = {
    val it = numberedAs(i)
    { ...s, processed: s.processed.union(Set(i)),
      now: if (ok) { ...s.now, held: s.now.held.set(it.r, it.cleaning) } else s.now,
      told: if (ok) s.told.union(Set(it.r)) else s.told, refused: if (ok) s.refused else s.refused.union(Set(it.r)),
      notices: if (ok and span(it.r, it.cleaning).intersect(s.now.entry) != Set()) s.notices.union(Set(it.r)) else s.notices,
      lastAnswer: Set((i, ok, s.now)) }
  }
  action confirmAs(i: int, ok: bool): bool = all { turn(i), s' = if (numberedAs(i).release) settled(i, s.now, 0) else answeredAs(i, ok) }
  // 重なりを、清掃の時間を除いた利用時間だけで比べる。
  def possibleByUse(i: int): bool = {
    val it = numberedAs(i)
    and {
      REQUESTS.forall(q => booking(q) != booking(it.r) and holds(s.now, q) implies use(q).intersect(use(it.r)) == Set()),
      newly(it.r, it.cleaning, s.now).intersect(s.now.entry) == Set(),
    }
  }
  action stepRangesByUse = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), confirmAs(i, i <= s.items.length() and possibleByUse(i)), entryArrives(e), changeCleaning, stutter }
  }
  // 同じ予約の元の時間と重なることも、断る理由にする。
  def possibleAgainstAll(i: int): bool = {
    val it = numberedAs(i)
    possible(it.r, it.cleaning, s.now) and REQUESTS.forall(q => q != it.r implies taken(s.now, q).intersect(span(it.r, it.cleaning)) == Set())
  }
  action stepOwnCounts = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), confirmAs(i, i <= s.items.length() and possibleAgainstAll(i)), entryArrives(e), changeCleaning, stutter }
  }
  // 塞いでいる外の予定を見ずに押さえる。
  def freeNow(i: int): bool = freeOfOthers(numberedAs(i).r, numberedAs(i).cleaning, s.now)
  action stepIgnoreEntry = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), confirmAs(i, i <= s.items.length() and freeNow(i)), entryArrives(e), changeCleaning, stutter }
  }
  // 手放す知らせを待たずに、自分で空ける。
  action freeAlone(r: str): bool = all { holds(s.now, r), s' = { ...s, now: { ...s.now, held: s.now.held.set(r, -1) }, lastAnswer: Set() } }
  action stepFreeAlone = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), confirm(i), freeAlone(r), entryArrives(e), changeCleaning, stutter }
  }
  // 手放す知らせで、同じ予約のほかの求めも空ける。
  action releaseBooking(i: int): bool = all {
    turn(i), numberedAs(i).release, val b = booking(numberedAs(i).r)
    s' = { ...settled(i, s.now, 0), now: { ...s.now, held: REQUESTS.mapBy(q => if (booking(q) == b) -1 else s.now.held.get(q)) } },
  }
  action stepReleaseBooking = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), all { i <= s.items.length() and not(numberedAs(i).release), confirm(i) }, releaseBooking(i), entryArrives(e), changeCleaning, stutter }
  }
  // 断った求めを、時間が空いた時に押さえる。
  action revive(i: int): bool = all {
    i.in(s.processed), numberedAs(i).r.in(s.refused), not(numbered(numberedAs(i).r, true)), possible(numberedAs(i).r, numberedAs(i).cleaning, s.now),
    s' = { ...s, now: { ...s.now, held: s.now.held.set(numberedAs(i).r, numberedAs(i).cleaning) }, lastAnswer: Set() },
  }
  action stepReviveRefused = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), confirm(i), revive(i), entryArrives(e), changeCleaning, stutter }
  }
  // 外の予定が届いた時に、重なる約束を消す。
  action entryDrops(e: Set[int]): bool = all {
    s.came == Set(),
    s' = { ...arrived(s.now, e), now: { entry: e, held: REQUESTS.mapBy(q => if (taken(s.now, q).intersect(e) != Set()) -1 else s.now.held.get(q)) } },
  }
  action stepEntryDrops = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), confirm(i), entryDrops(e), changeCleaning, stutter }
  }
  // 外の予定も、前の番号を処理し終えるまで待たせる。
  action entryComes(e: Set[int]): bool = all { s.came == Set(), s' = { ...s, came: e, lastAnswer: Set() } }
  action entryAfterNumbers: bool = all { s.came != s.now.entry, s.processed.size() == s.items.length(), s' = arrived(s.now, s.came) }
  action stepEntryWaits = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), confirm(i), entryComes(e), entryAfterNumbers, changeCleaning, stutter }
  }
  // すでに約束した時間が外の予定に重なる延長を押さえた時に、重なりを知らせない。
  action confirmSilently(i: int): bool = all { turn(i), s' = { ...settled(i, s.now, numberedAs(i).cleaning), notices: s.notices } }
  action stepHoldSilently = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), confirmSilently(i), entryArrives(e), changeCleaning, stutter }
  }
  // 外の予定を残した後、重なりを知らせる義務を残す前に止まる。
  action entryStops(e: Set[int]): bool = all { s.came == Set(), s' = { ...arrived(s.now, e), notices: s.notices } }
  action stepNoticeApart = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    nondet e = ENTRIES.oneOf()
    any { accept(r), giveUp(r), confirm(i), entryStops(e), changeCleaning, stutter }
  }
}
