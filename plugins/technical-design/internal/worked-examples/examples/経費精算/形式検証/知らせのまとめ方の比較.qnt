// 届いた知らせを、いつ支払いにまとめ、何を残すか。三つのパターンに、同じ条件と同じ失敗を当てて比べる。
// 条件（どのパターンも同じ性質で判定する）と、もとになる業務の決まりか要件：
//   neverCountedTwice  [支払いを一度だけ数える](../題材の説明.md#知らせと支払い)。貸しスタジオの二度の買い物から、三件めの支払いを作らない
//   neverMerged        [支払いを一度だけ数える](../題材の説明.md#知らせと支払い)。10時の分と14時の分の明細が、同じ支払いに結び付かない
//   linkStays          [結び付いた知らせ](../題材の説明.md#知らせと支払い)。槙野が答えない限り、結び付いた知らせは動かない
//   neverOwnForCard    [明細がある時の払い元の答え](../機能/立替の払い戻し.md#約束すること)。カードで払ったトナーに、「相良のお金」と答えない
//
// 失敗：応答が失われて同じ受け渡しがもう一度届く、処理が確定の前に止まる、二つの処理が同じ記録を読んでから確定する、
//       明細がまとめて届くか順が入れ替わる、番号の無い同じ明細が別の受け渡しで届く。
// 条件、状態、失敗、操作はこのファイルで一度だけ書き、パターンは Pattern の値だけで区別する。
// 捨てたもの：速報、番号のある明細、返金、金額の違い、事業分、締め。貸しスタジオの確定に番号が無く、14時の分の利用日が2日ずれるのは、比べるために置いた場面である。
//
//   quint verify "知らせのまとめ方の比較.qnt" --backend=tlc --step=step1 --invariants neverCountedTwice neverMerged linkStays neverOwnForCard → 違反なし。「一緒に確定」の方式
//   quint verify "知らせのまとめ方の比較.qnt" --backend=tlc --step=step2 --invariants neverCountedTwice neverMerged neverOwnForCard → 違反なし。「読むたびに計算」の方式
//   quint verify "知らせのまとめ方の比較.qnt" --backend=tlc --step=step2 --invariants linkStays
//     → 違反。「読むたびに計算」の方式は、後から届いた明細で、結び付いた明細が確認待ちに戻る。
//   quint verify "知らせのまとめ方の比較.qnt" --backend=tlc --step=step2Ordered --invariants neverCountedTwice neverMerged linkStays neverOwnForCard → 違反なし。「読むたびに計算」の方式に、起きた順の計算を足した
//   quint verify "知らせのまとめ方の比較.qnt" --backend=tlc --step=step3 --invariants neverCountedTwice neverMerged linkStays → 違反なし。「後から判定」の方式
//   quint verify "知らせのまとめ方の比較.qnt" --backend=tlc --step=step3 --invariants neverOwnForCard
//     → 違反。「後から判定」の方式は、受け取った明細を判定する前に、「相良のお金」と答える。
//   quint verify "知らせのまとめ方の比較.qnt" --backend=tlc --step=step3Days --invariants neverCountedTwice neverMerged linkStays neverOwnForCard → 違反なし。「後から判定」の方式に、判定し終えた時に日付を進めることを足した
//   quint test "知らせのまとめ方の比較.qnt" → 三つのパターンで、届いた知らせが片付くまでの例と、禁じた答えを拒む例
module matching_patterns {
  type Pattern = {
    keeps: str,        // まとめた結果をどう持つか。saved（保存する）、derived（保存せず、読むたびに計算する）
    judges: str,       // いつ判定するか。atOnce（受け取りと同じトランザクション）、later（受け取った後の、別のトランザクション）
    inOrder: bool,     // derived の計算方法。true なら、受け取りと答えを起きた順に当てる。false なら、いまある知らせ全部を一度に判定する
    checksSeen: bool,  // 答えを確定する時に、槙野が見た内容が、いまと同じかを確かめる
    serial: bool,      // 同じ事業者の判定を一つずつ確定し、待った後に読み直す（[ロック後の読み直し](../全体.md#一つずつ確定する)）
    allOrNone: bool,   // 一つのトランザクションの変更が、全部残るか、一つも残らない（[一括確定](../全体.md#一つずつ確定する)）
    showsDays: str,    // 「明細が何日の分まで届いたか」を進める時。received（受け取った時）、judged（判定し終えた時）
  }
  // 「一緒に確定」の方式：受け取りと判定を一度に確定し、知らせと支払いの両方を残す。
  pure val AT_ONCE: Pattern =
    { keeps: "saved", judges: "atOnce", inOrder: true, checksSeen: true, serial: true, allOrNone: true, showsDays: "received" }
  // 「読むたびに計算」の方式：知らせと答えだけを足していき、支払いは読むたびに計算する。
  pure val DERIVED: Pattern =
    { keeps: "derived", judges: "atOnce", inOrder: false, checksSeen: true, serial: true, allOrNone: true, showsDays: "received" }
  // 「後から判定」の方式：受け取りだけを先に確定し、判定は後から別に確定する。
  pure val LATER: Pattern =
    { keeps: "saved", judges: "later", inOrder: true, checksSeen: true, serial: true, allOrNone: true, showsDays: "received" }
  // 「読むたびに計算」の方式と3に、仕組みを一つ足したもの
  pure val DERIVED_ORDERED: Pattern = { ...DERIVED, inOrder: true }
  pure val LATER_DAYS: Pattern = { ...LATER, showsDays: "judged" }

  // 確定したカードの明細。どれにも番号が無い。
  //   A   貸しスタジオ3,300円、利用日5月14日。10時の領収書と同じ支払い
  //   A2  A と同じ内容が、別の受け渡しでもう一度届いたもの
  //   B   貸しスタジオ3,300円、利用日5月16日。14時の支払いで、領収書は無い
  //   T   トナー7,480円。相良が「自分のお金で払った」と記録した領収書と同じ支払い。相良が現金で払っていれば、届かない
  pure val NOTICES: Set[str] = Set("A", "A2", "B", "T")
  pure val PARCELS: Set[str] = Set("first", "later", "again")   // 受け渡し。どの順にも、何度でも届く
  // 行き先：none（届いていないか、まだ判定していない）、ask（確認待ち）、R10（10時の領収書の支払い）、newA、newB（新しい支払い）、toner（トナーの支払い）
  type Places = str -> str
  type Event = { got: Set[str], who: str, says: str }        // 受け取った知らせか、槙野の答え
  type View = { place: Places, said: str -> str, held: Set[str], covered: bool }

  var card: bool                  // 相良が、トナーを従業員用カードで払った（事実。経費アプリは知らない）
  var bundled: bool               // 連携が止まっていて、A、B、T が一度にまとめて届く
  var held: Set[str]              // 受け取って残した知らせ
  var log: List[Event]            // 起きた順の、受け取りと答え（「読むたびに計算」の方式の計算に使う）
  var place: Places               // 知らせの行き先。derived では、いま計算した答え
  var said: str -> str            // 槙野の答え。none、same（同じ支払い）、apart（別の支払い）
  var made: str -> int            // その明細から、新しい支払いを作った回数
  var covered: bool               // トナーを払った日の2日後の分までの明細を、受け取った
  var shown: bool                 // その日の分まで届いたと、立替への答えに使っている
  var told: str                   // 立替への、いちばん後の答え。ask（払い元が未定）、own（相良のお金）、business（事業のお金）
  var job: { on: bool, parcel: str, view: View }   // 読み終えて、まだ確定していない取り込みか判定
  var screen: { on: bool, view: View }             // 槙野がパソコンで開いたままの画面
  var moved: bool                 // 槙野が答えていないのに、結び付いた知らせが動いた

  pure val NOWHERE: Places = NOTICES.mapBy(_ => "none")
  pure val EMPTY: View = { place: NOWHERE, said: NOWHERE, held: Set(), covered: false }
  pure val IDLE = { on: false, parcel: "none", view: EMPTY }
  pure def open(p: str): bool = p == "none" or p == "ask"
  def contents(d: str): Set[str] = {
    val late = if (card) Set("B", "T") else Set("B")
    if (d == "again") Set("A2") else if (d == "first") (if (bundled) late.union(Set("A")) else Set("A")) else if (d == "later" and not(bundled)) late else Set()
  }
  def covers(d: str): bool = if (bundled) d == "first" else d == "later"
  def now: View = { place: place, said: said, held: held, covered: covered }

  // [支払いを一度だけ数える](../題材の説明.md#知らせと支払い)、[そろった知らせの判定](../題材の説明.md#知らせと支払い)、[確認待ち](../題材の説明.md#知らせと支払い)、[結び付いた知らせ](../題材の説明.md#知らせと支払い)。確認待ちの知らせと新しい知らせを、そろった状態で判定する。結び付いた知らせは、槙野の答えでだけ動く。
  pure def judge(old: Places, fresh: Set[str], s: str -> str): Places = {
    val batch = NOTICES.filter(n => old.get(n) == "ask" or fresh.contains(n))
    val withB = s.get("B") == "same" or (old.get("B") == "R10" and s.get("B") != "apart")
    val withA = s.get("A") == "same" or old.get("A") == "R10"
    val openB = batch.contains("B") and s.get("B") == "none"
    val twin = batch.contains("A2") and s.get("A2") == "none"
    val a = if (s.get("A") == "same") "R10" else if (not(batch.contains("A"))) old.get("A")
            else if (withB) "newA" else if (openB or twin) "ask" else "R10"
    val b = if (s.get("B") == "same") "R10" else if (s.get("B") == "apart") "newB" else if (not(batch.contains("B"))) old.get("B")
            else if (withA) "newB" else "ask"
    val a2 = if (s.get("A2") == "same" and not(open(a))) a else if (batch.contains("A2")) "ask" else old.get("A2")
    val t = if (s.get("T") == "same") "toner" else if (batch.contains("T")) "ask" else old.get("T")
    Map("A" -> a, "A2" -> a2, "B" -> b, "T" -> t)
  }
  // 「読むたびに計算」の方式の計算
  pure def compute(p: Pattern, events: List[Event], h: Set[str], s: str -> str): Places =
    if (p.inOrder) events.foldl({ pl: NOWHERE, s: NOWHERE }, (acc, e) => {
      val answers = if (e.who == "none") acc.s else acc.s.set(e.who, e.says)
      { pl: judge(acc.pl, e.got, answers), s: answers }
    }).pl
    else judge(NOWHERE, h, s)
  // [払い元の答え](../題材の説明.md#立替)
  pure def answerFor(pl: Places, days: bool): str =
    if (pl.get("T") == "toner") "business" else if (pl.get("T") == "ask" or not(days)) "ask" else "own"
  pure def shifted(old: Places, new: Places, but: str): bool =
    NOTICES.exists(n => n != but and not(open(old.get(n))) and new.get(n) != old.get(n))
  pure def plus(n: int, more: bool): int = if (more and n < 2) n + 1 else n     // 2は、二回以上
  pure def creates(old: Places, new: Places, n: str): bool = not(Set("newA", "newB").contains(old.get(n))) and Set("newA", "newB").contains(new.get(n))

  action start(c: bool, b: bool): bool = all {
    card' = c, bundled' = b,
    held' = Set(), log' = [], place' = NOWHERE, said' = NOWHERE, made' = Set("A", "B").mapBy(_ => 0), covered' = false, shown' = false,
    told' = "ask", job' = IDLE, screen' = { on: false, view: EMPTY }, moved' = false,
  }
  action init = {
    nondet c = Set(true, false).oneOf()
    nondet b = Set(true, false).oneOf()
    start(c, b)
  }
  // 結果を確定する。base は判定に使った読み取り、new は確定する行き先。
  action settle(p: Pattern, base: Places, new: Places, days: bool, answered: str): bool = all {
    place' = new, shown' = days, told' = answerFor(new, days), moved' = (moved or shifted(place, new, answered)),
    made' = made.keys().mapBy(n => plus(made.get(n), p.keeps == "saved" and creates(base, new, n))),
    card' = card, bundled' = bundled,
  }
  // 途中の割り込みなしに、受け渡しを一つ受け取る。応答が失われた受け渡しは、もう一度届く。同じ受け渡しの同じ順番の知らせは、増やさない。
  action receive(p: Pattern, d: str): bool = {
    val fresh = contents(d).exclude(held)
    val h = held.union(fresh)
    val l = if (p.keeps == "saved" or fresh == Set()) log else log.append({ got: fresh, who: "none", says: "none" })
    val c = covered or covers(d)
    val new = if (p.keeps == "derived") compute(p, l, h, said) else if (p.judges == "atOnce") judge(place, fresh, said) else place
    all {
      d == "again" implies held.contains("A"), contents(d) != Set(),
      held' = h, log' = l, covered' = c, said' = said, job' = job, screen' = screen,
      settle(p, place, new, if (p.showsDays == "received") c else shown, "none"),
    }
  }
  // 取り込み（「一緒に確定」の方式）か、後からの判定（「後から判定」の方式）が、いまの記録を読む。確定するまでの間に、ほかの操作が確定できる。
  action begin(p: Pattern, d: str): bool = all {
    p.keeps == "saved", not(job.on), if (p.judges == "atOnce") contents(d) != Set() and (d == "again" implies held.contains("A")) else d == "judge",
    job' = { on: true, parcel: d, view: now },
    held' = held, log' = log, covered' = covered, said' = said, screen' = screen, settle(p, place, place, shown, "none"),
  }
  action commit(p: Pattern, parcel: str, v: View): bool = {
    val judging = parcel == "judge"
    val fresh = if (judging) v.held.filter(n => v.place.get(n) == "none") else contents(parcel).exclude(v.held)
    val result = judge(v.place, fresh, v.said)
    val new = NOTICES.mapBy(n => if (open(v.place.get(n)) and v.held.union(fresh).contains(n)) result.get(n) else place.get(n))   // 判定した行だけを書く
    val c = if (judging) covered else covered or covers(parcel)
    all {
      p.serial implies v == now,
      judging or fresh.intersect(held) == Set(),       // 同じ知らせが先に確定していれば、一意の制約で全体が取り消される
      held' = if (judging) held else held.union(fresh), log' = log, covered' = c, said' = said, screen' = screen,
      settle(p, v.place, new, if (p.showsDays == "judged") v.covered or shown else c, "none"),
    }
  }
  action finish(p: Pattern): bool = all { job.on, commit(p, job.parcel, job.view), job' = IDLE }
  // 「後から判定」の方式の別の判定が、途中の割り込みなしに終わる。
  action judgeNow(p: Pattern): bool = all { p.judges == "later", commit(p, "judge", now), job' = job }
  // 途中で止まる。[一括確定](../全体.md#一つずつ確定する) があれば何も残らない。無ければ、作った支払いだけが残る。
  action stop(p: Pattern): bool = {
    val v = job.view
    val fresh = if (job.parcel == "judge") v.held.filter(n => v.place.get(n) == "none") else contents(job.parcel).exclude(v.held)
    val result = judge(v.place, fresh, v.said)
    all {
      job.on, job' = IDLE, made' = if (p.allOrNone) made else made.keys().mapBy(n => plus(made.get(n), creates(v.place, result, n))),
      card' = card, bundled' = bundled, held' = held, log' = log, place' = place, said' = said, covered' = covered, shown' = shown, told' = told,
      screen' = screen, moved' = moved,
    }
  }
  // 「読むたびに計算」の方式の受け取りが途中で止まる。[一括確定](../全体.md#一つずつ確定する) が無ければ、「何日の分まで届いたか」だけが残る。
  action stopAppending(p: Pattern, d: str): bool = all {
    p.keeps == "derived", not(p.allOrNone), covers(d), covered' = true,
    held' = held, log' = log, said' = said, job' = job, screen' = screen, settle(p, place, place, true, "none"),
  }
  // 槙野は、見えているものから答える。B だけが見えていれば、利用日がずれた10時の分だと思い、「同じ支払い」と答える。A も見えていれば、「別の支払い」と答える。
  pure def reply(v: View, n: str): str = if (n == "B" and v.place.get("A") != "none") "apart" else "same"
  action record(p: Pattern, v: View, n: str): bool = {
    val s = said.set(n, reply(v, n))
    val l = if (p.keeps == "saved") log else log.append({ got: Set(), who: n, says: reply(v, n) })
    val new = if (p.keeps == "derived") compute(p, l, held, s) else judge(place, Set(), s)
    all {
      v.place.get(n) == "ask", said.get(n) == "none", p.checksSeen implies v == now,
      said' = s, log' = l, held' = held, covered' = covered, job' = job, settle(p, place, new, shown, n),
    }
  }
  action answerNow(p: Pattern, n: str): bool = all { record(p, now, n), screen' = screen }             // スマートフォンで、いまの内容を見て答える
  action answerOld(p: Pattern, n: str): bool = all { screen.on, record(p, screen.view, n), screen' = { on: false, view: EMPTY } }   // 開いたままの画面で答える
  action openScreen(p: Pattern): bool = all {
    not(screen.on), NOTICES.exists(n => place.get(n) == "ask"), screen' = { on: true, view: now },
    held' = held, log' = log, covered' = covered, said' = said, job' = job, settle(p, place, place, shown, "none"),
  }
  action closeScreen(p: Pattern): bool = all {
    screen.on, screen' = { on: false, view: EMPTY },
    held' = held, log' = log, covered' = covered, said' = said, job' = job, settle(p, place, place, shown, "none"),
  }
  action stepOf(p: Pattern): bool = {
    nondet d = PARCELS.oneOf()
    nondet j = PARCELS.union(Set("judge")).oneOf()
    nondet n = NOTICES.oneOf()
    any {
      receive(p, d), begin(p, j), finish(p), stop(p), judgeNow(p), stopAppending(p, d),
      answerNow(p, n), openScreen(p), answerOld(p, n), closeScreen(p),
    }
  }
  action step1 = stepOf(AT_ONCE)
  action step2 = stepOf(DERIVED)
  action step2Ordered = stepOf(DERIVED_ORDERED)
  action step3 = stepOf(LATER)
  action step3Days = stepOf(LATER_DAYS)
  action step = step1

  // どのパターンにも当てる条件
  val neverCountedTwice = made.get("A") + made.get("B") <= 1        // 貸しスタジオは、領収書の支払いと合わせて二件まで
  val neverMerged = not(place.get("A") == "R10" and place.get("B") == "R10")
  val linkStays = not(moved)
  val neverOwnForCard = told == "own" implies not(card)

  // 「一緒に確定」の方式。まとめて届いた明細をそろえて判定し、槙野が10時の分とトナーに答えると、14時の分は候補が無くなって新しい支払いになり、トナーは事業のお金になる。
  run atOnceTest = start(true, true).then(receive(AT_ONCE, "first")).expect(place.get("A") == "ask" and place.get("B") == "ask" and told == "ask")
    .then(answerNow(AT_ONCE, "A")).then(answerNow(AT_ONCE, "T"))
    .expect(place.get("A") == "R10" and place.get("B") == "newB" and made.get("B") == 1 and told == "business")
  // 応答が失われた受け渡しは増えず、別の受け渡しで届いた同じ明細は、確認待ちになる。
  run arrivesAgainTest = start(false, false).then(receive(AT_ONCE, "first")).then(receive(AT_ONCE, "first")).then(receive(AT_ONCE, "again"))
    .expect(place.get("A") == "R10" and place.get("A2") == "ask" and made.get("A") == 0)
  // 14時の分だけを見て開いた画面の答えは、10時の分が届いた後では拒む。
  run oldScreenRefusedTest = start(true, false).then(receive(AT_ONCE, "later")).then(openScreen(AT_ONCE)).then(receive(AT_ONCE, "first"))
    .then(answerOld(AT_ONCE, "B")).fail()
  // 定刻の取り込みが読んだ後に、手動の取り込みが先に確定する。先に読んだほうは確定できず、読み直す。
  run readBeforeOtherTest = start(false, false).then(begin(AT_ONCE, "first")).then(receive(AT_ONCE, "later")).then(finish(AT_ONCE)).fail()
  // 「読むたびに計算」の方式。10時の領収書と結び付いた明細が、14時の分が届くと外れる。
  run derivedMovesTest = start(false, false).then(receive(DERIVED, "first")).expect(place.get("A") == "R10")
    .then(receive(DERIVED, "later")).expect(place.get("A") == "ask" and moved)
  run derivedOrderedTest = start(true, false).then(receive(DERIVED_ORDERED, "first")).then(receive(DERIVED_ORDERED, "later"))
    .expect(place.get("A") == "R10" and place.get("B") == "newB" and told == "ask").then(answerNow(DERIVED_ORDERED, "T")).expect(told == "business")
  // 「後から判定」の方式。トナーの明細を受け取ったのに、判定するまでの間、「相良のお金」と答える。
  run laterAnswersEarlyTest = start(true, false).then(receive(LATER, "later")).expect(place.get("T") == "none" and told == "own")
  run laterDaysTest = start(true, false).then(receive(LATER_DAYS, "later")).expect(told == "ask").then(judgeNow(LATER_DAYS))
    .expect(place.get("T") == "ask" and told == "ask").then(answerNow(LATER_DAYS, "T")).expect(told == "business")
}
