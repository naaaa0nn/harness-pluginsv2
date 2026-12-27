// 求め、手放し、外の予定、設定の変更が重なっても、別々の予約の範囲を重ねず、外の予定との重なりを見落とさないか。
// 確かめる決まりと性質：
//   貸し出せる時間の業務知識「状態不変条件1」、BDD-SPACE-AVAILABILITY-018 → rangesDisjoint
//   同「状態不変条件2」、BDD-SPACE-AVAILABILITY-019 → releasedNotHeld
//   同「保証」「外の予定が届く」 → heldUntilReleased
//   同「遷移制約」、BDD-SPACE-AVAILABILITY-005 → refusedStays
//   同「状態不変条件3」、BDD-SPACE-AVAILABILITY-020 → overlapsNotified
//   同「有効期間」「出来事の順序」、BDD-SPACE-AVAILABILITY-008、021 → noneAfterArrival
//   貸し出せる時間の永続化「操作が重なったとき」、BDD-SPACE-AVAILABILITY-022 → refusedOnlyForCause
//   貸し出せる時間の業務知識「判定時点」、BDD-SPACE-AVAILABILITY-024 → cleaningAsOfAccept
//
// 番号を付けることと、その番号を処理して確定することを分け、間に外の予定と設定の変更が入るようにする。
// 確定する時は、その時の記録で判定する。読んだ事実は確定に使わないので、「読む」一歩は「_直す前」だけに置く。
//
// 前提：番号は「予約の約束」が受け付けた順に付ける。知らせが入れ替わる、二度届く、届かないことは、
// 業務連携の「押さえる求めと手放す知らせ.qnt」で調べてあり、ここでは試さない。
// 捨てたもの：貸す時間、予定の書き換えと貸す人の答え（「外の予定の書き換えと答え.qnt」で調べる）。
// 清掃の時間は、0か1区切りである。外の予定は一件で、一度だけ届く。
module overlap {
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
    came: Set[int],               // 予定表から届いた外の予定の時間（検査のための記録）
    told: Set[str],               // 「押さえた」と答えた求め（検査のための記録）
    refused: Set[str],            // 「断った」と答えた求め（検査のための記録）
    notices: Set[str],            // 外の予定との重なりを知らせる義務が残っている求め
    lastAnswer: Set[(int, bool, View)] // 最後に答えた番号、答え、その時の記録
  }
  var s: State

  pure def start(c: int): State = {
    items: List(), processed: Set(), now: { held: REQUESTS.mapBy(_ => -1), entry: Set() }, cleaning: c,
    came: Set(), told: Set(), refused: Set(), notices: Set(), lastAnswer: Set(),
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
    { ...s, processed: s.processed.union(Set(i)), now: now,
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
  action step = {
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

  // 前件に届く例
  // 申し込み、延長し、元の求めを手放すところまで進む。
  run extendedTest =
    (s' = start(1)).then(accept("a")).then(confirm(1)).then(accept("c")).then(confirm(2)).then(giveUp("a")).then(confirm(3))
      .expect(holds(s.now, "c") and not(holds(s.now, "a")))
  // BDD-SPACE-AVAILABILITY-018 を縮めた例：b が先の番号で、延長 c が後の番号である。清掃の時間があれば、c は断られる。
  run laterNumberRefusedTest =
    (s' = start(1)).then(accept("a")).then(confirm(1)).then(accept("b")).then(accept("c")).then(confirm(2)).then(confirm(3))
      .expect(holds(s.now, "b") and not(holds(s.now, "c")) and holds(s.now, "a"))
  // 清掃の時間が無ければ、どちらも押さえられる。
  run bothFitTest =
    (s' = start(0)).then(accept("a")).then(confirm(1)).then(accept("b")).then(accept("c")).then(confirm(2)).then(confirm(3))
      .expect(holds(s.now, "b") and holds(s.now, "c"))
  // 前の番号を処理し終えるまでは、後の番号を確定できない。
  run waitsForEarlierTest = (s' = start(1)).then(accept("a")).then(accept("b")).then(confirm(2)).fail()
  // BDD-SPACE-AVAILABILITY-008 を縮めた例：番号を付けた b を処理する前に外の予定が届くと、b は断られる。
  run entryBeforeTurnTest =
    (s' = start(0)).then(accept("b")).then(entryArrives(Set(3, 4))).then(confirm(1)).expect(not(holds(s.now, "b")))
  // BDD-SPACE-AVAILABILITY-014 を縮めた例：すでに約束した時間だけに外の予定が重なるなら、延長を押さえ、重なりを知らせる。
  run extendedOverEntryTest =
    (s' = start(0)).then(accept("a")).then(confirm(1)).then(entryArrives(Set(2))).then(accept("c")).then(confirm(2))
      .expect(holds(s.now, "c") and s.notices == Set("a", "c"))
  // BDD-SPACE-AVAILABILITY-005 を縮めた例：断った延長 c は、断る理由だった b を手放しても、断ったままである。
  run refusedThenFreedTest =
    (s' = start(1)).then(accept("a")).then(confirm(1)).then(accept("b")).then(accept("c")).then(confirm(2)).then(confirm(3))
      .then(giveUp("b")).then(confirm(4)).expect(not(holds(s.now, "b")) and not(holds(s.now, "c")) and "c".in(s.refused))
  // BDD-SPACE-AVAILABILITY-024 を縮めた例：受け付けた後に清掃の時間が変わる。
  run cleaningChangedTest =
    (s' = start(1)).then(accept("b")).then(changeCleaning).then(confirm(1)).expect(s.now.held.get("b") == 1 and s.cleaning == 0)
}
