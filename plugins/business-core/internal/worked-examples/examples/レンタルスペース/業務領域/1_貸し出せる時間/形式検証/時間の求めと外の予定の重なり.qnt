// 求め、手放し、外の予定、設定の変更が重なっても、別々の予約の範囲を重ねず、外の予定との重なりを見落とさないか（直した後）。
// 確かめる決まりと性質：
//   貸し出せる時間の業務知識「状態不変条件1」、BDD-SPACE-AVAILABILITY-018 → rangesDisjoint
//   同「状態不変条件2」「遷移制約」、BDD-SPACE-AVAILABILITY-019 → releasedNotHeld
//   同「状態不変条件3」、BDD-SPACE-AVAILABILITY-020、021 → overlapsNotified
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
//
//   quint verify "時間の求めと外の予定の重なり.qnt" --backend=tlc --invariants rangesDisjoint releasedNotHeld overlapsNotified refusedOnlyForCause cleaningAsOfAccept → 違反なし
//   quint test "時間の求めと外の予定の重なり.qnt" → 前件に届く例
module overlap {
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
    notices: Set[str],            // 外の予定との重なりを知らせる義務が残っている求め
    lastAnswer: Set[(int, bool, View)] // 最後に答えた番号、答え、その時の記録
  }
  var s: State

  pure def start(c: int): State = {
    items: List(), processed: Set(), now: { held: REQUESTS.mapBy(_ => -1), entry: false }, cleaning: c,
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
    { ...s, processed: s.processed.union(Set(i)), now: now,
      notices: if (ok and v.entry and span(it.r, c).intersect(ENTRY) != Set()) s.notices.union(Set(it.r)) else s.notices,
      lastAnswer: if (it.release) Set() else Set((i, ok, s.now)) }
  }
  // 前の番号をすべて処理し終えていて、まだ処理していない番号
  def turn(i: int): bool = and { i <= s.items.length(), not(i.in(s.processed)), 1.to(i - 1).subseteq(s.processed) }
  action changeCleaning: bool = s' = { ...s, cleaning: 1 - s.cleaning, lastAnswer: Set() }
  def arrived(v: View): State = { ...s, now: { ...s.now, entry: true }, notices: overlapping(v), lastAnswer: Set() }
  action stutter = s' = s
  action confirm(i: int): bool = all { turn(i), s' = settled(i, s.now, numberedAs(i).cleaning) }
  action entryArrives: bool = all { not(s.now.entry), s' = arrived(s.now) }
  action step = {
    nondet r = REQUESTS.oneOf()
    nondet i = 1.to(6).oneOf()
    any { accept(r), giveUp(r), confirm(i), entryArrives, changeCleaning, stutter }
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
    (s' = start(0)).then(accept("b")).then(entryArrives).then(confirm(1)).expect(s.now.entry and not(holds(s.now, "b")))
  // BDD-SPACE-AVAILABILITY-024 を縮めた例：受け付けた後に清掃の時間が変わる。
  run cleaningChangedTest =
    (s' = start(1)).then(accept("b")).then(changeCleaning).then(confirm(1)).expect(s.now.held.get("b") == 1 and s.cleaning == 0)
}
