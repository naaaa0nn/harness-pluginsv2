// 締める前後に売上が変わり、答えが遅れて届くとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「締めの前後の売上の変更.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module sales_payout_before {
  // 何度目の答えか、売上、決まっていない額
  type Answer = { ver: int, sale: int, undecided: int }
  pure val MONTHS = 3    // 締めの回数。探索のための上限で、業務の上限ではない
  pure val LAST = 2      // 答えが変わる回数。同じく探索のための上限である
  pure val FIRST: Answer = { ver: 0, sale: 2, undecided: 0 }   // 約束どおりの利用料

  // 返金と請求の側
  var truth: Answer            // いまの答え
  var month: int               // 次に来る締め。0時を過ぎるたびに一つ進む
  var sent: Set[Answer]
  var lists: int -> int        // 締めごとに、何度目の答えまで出したかの一覧
  // 貸す人への精算の側
  var got: Set[Answer]
  var gotLists: Set[int]       // 届いた一覧
  var statements: List[int]    // 締めた明細ごとの、足し引きした売上。後ろに足すだけである
  // 検査のためだけに持つ
  var payable: List[int]       // 締めごとの、0時の時点での、売上から決まっていない額を引いた額
  var saleAt: List[int]        // 締めごとの、0時の時点での売上
  var skipped: Set[int]        // 答えを確かめられず、この予約を外した締め

  action init = all {
    truth' = FIRST, month' = 0, sent' = Set(), lists' = Map(), got' = Set(FIRST), gotLists' = Set(),
    statements' = List(), payable' = List(), saleAt' = List(), skipped' = Set(),
  }
  action keepRefund = all { truth' = truth, month' = month, sent' = sent, lists' = lists, payable' = payable, saleAt' = saleAt }
  action keepPayout = all { got' = got, gotLists' = gotLists, statements' = statements, skipped' = skipped }
  action same = all { keepRefund, keepPayout }

  // 返金と請求の側。相手が締めたかは見ない。
  action answerWith(s: int, d: int): bool = all {
    truth.ver < LAST, month < MONTHS, d <= s, s != truth.sale or d != truth.undecided,
    val a: Answer = { ver: truth.ver + 1, sale: s, undecided: d }
    all { truth' = a, sent' = sent.union(Set(a)) },
    month' = month, lists' = lists, payable' = payable, saleAt' = saleAt, keepPayout,
  }
  // 締める日の0時になる。前の日までに出した答えの一覧を伝える。
  action midnight = all {
    month < MONTHS, month' = month + 1, lists' = lists.put(month, truth.ver), payable' = payable.append(truth.sale - truth.undecided),
    saleAt' = saleAt.append(truth.sale),
    truth' = truth, sent' = sent, keepPayout,
  }

  // 貸す人への精算の側。
  action receive(a: Answer): bool = all {
    sent.contains(a), got' = got.union(Set(a)), keepRefund,
    gotLists' = gotLists, statements' = statements, skipped' = skipped,
  }
  action receiveList(m: int): bool = all {
    lists.keys().contains(m), gotLists' = gotLists.union(Set(m)), keepRefund,
    got' = got, statements' = statements, skipped' = skipped,
  }
  val closing = statements.length()                          // 次に締める回
  val billed = statements.foldl(0, (sum, x) => sum + x)      // これまでの明細に入れた売上
  // 決まった額まで足す。もう払った額が決まらなくなっただけなら引かず、いまの売上を超えた分だけを引く。
  pure def adjustment(a: Answer, already: int): int =
    if (already < a.sale - a.undecided) a.sale - a.undecided - already
    else if (already > a.sale) a.sale - already else 0
  action writeStatement(a: Answer): bool = all {
    statements' = statements.append(adjustment(a, billed)), keepRefund,
    got' = got, gotLists' = gotLists, skipped' = skipped,
  }
  // 一覧と、一覧にある答えが届いてから、その答えで締める。後から出た答えは使わない。
  action close = all {
    gotLists.contains(closing), got.exists(a => a.ver == lists.get(closing)),
    nondet a = got.oneOf()
    all { a.ver == lists.get(closing), writeStatement(a) },
  }
  // 20日の17時になっても確かめられなければ、この予約を外して締める。
  action closeOnTwentieth = all {
    closing < month, not(gotLists.contains(closing) and got.exists(a => a.ver == lists.get(closing))),
    statements' = statements.append(0), skipped' = skipped.union(Set(closing)), keepRefund,
    got' = got, gotLists' = gotLists,
  }
  action receiveAny = all { sent != Set(), nondet a = sent.oneOf() receive(a) }
  action receiveListAny = all { month > 0, nondet m = lists.keys().oneOf() receiveList(m) }
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet s = 0.to(2).oneOf()
    nondet d = 0.to(2).oneOf()
    any { answerWith(s, d), midnight, receiveAny, receiveListAny, close, closeOnTwentieth, same }
  }

  pure def total(xs: List[int]): int = xs.foldl(0, (sum, x) => sum + x)
  // 締めるたびに、それまでの明細の合計が、0時の時点で、決まった額以上、売上以下である。外した締めでは、何も動かない。
  val billedOnce = statements.indices().forall(i =>
    if (skipped.contains(i)) statements[i] == 0
    else total(statements.slice(0, i + 1)) >= payable[i] and total(statements.slice(0, i + 1)) <= saleAt[i])
  // 売上を足した締めでは、合計が、0時の時点で決まった額を超えない。
  val undecidedIsHeldBack = statements.indices().forall(i => statements[i] > 0 implies total(statements.slice(0, i + 1)) <= payable[i])
  // 払った額を引くのは、いまの売上が、払った額より少ないと決まったときだけである。
  val paidStaysUntilDecided = statements.indices().forall(i => statements[i] < 0 implies total(statements.slice(0, i + 1)) == saleAt[i])

  // 収束。どの前提で終わるかを分けて調べる。
  val allClosed = closing == MONTHS
  temporal timePasses = weakFair(midnight, month)
  temporal readyIsClosed = weakFair(close, statements)
  temporal twentiethComes = weakFair(closeOnTwentieth, statements)
  temporal answersArrive = weakFair(receiveNewAnswer, got)
  temporal listsArrive = weakFair(receiveNewList, gotLists)
  action receiveNewAnswer = all { sent.exclude(got) != Set(), nondet a = sent.exclude(got).oneOf() receive(a) }
  action receiveNewList = all { lists.keys().exclude(gotLists) != Set(), nondet m = lists.keys().exclude(gotLists).oneOf() receiveList(m) }
  temporal everyMonthCloses = (timePasses and readyIsClosed and twentiethComes) implies eventually(allClosed)
  temporal closesWithoutTwentieth = (timePasses and readyIsClosed) implies eventually(allClosed)
  temporal closesIfAllArrive = (timePasses and readyIsClosed and answersArrive and listsArrive) implies eventually(allClosed)
  temporal neverSkipped = (timePasses and readyIsClosed and twentiethComes) implies always(skipped == Set())

  val newest = got.fold(0, (top, a) => if (a.ver > top) a.ver else top)
  val listed = gotLists.contains(closing) and got.exists(a => a.ver == lists.get(closing))
  action others(s: int, d: int): bool = any { answerWith(s, d), midnight, receiveAny, receiveListAny, same }
  // 一覧を待たず、その時に届いている、いちばん後の答えで締める。
  action closeAtOnce = all { closing < month, nondet a = got.oneOf() all { a.ver == newest, writeStatement(a) } }
  action stepCloseAtOnce = {
    nondet s = 0.to(2).oneOf()
    nondet d = 0.to(2).oneOf()
    any { others(s, d), closeAtOnce }
  }
  // 一覧は待つが、何度目かを見ずに、届いている答えのどれかで締める。
  action closeWithAny = all { closing < month, listed, nondet a = got.oneOf() writeStatement(a) }
  action stepLastArrived = {
    nondet s = 0.to(2).oneOf()
    nondet d = 0.to(2).oneOf()
    any { others(s, d), closeWithAny }
  }
  // 一覧は待つが、0時の後に決めた答えでも、届いていれば使う。
  action closeWithNewest = all { closing < month, listed, nondet a = got.oneOf() all { a.ver == newest, writeStatement(a) } }
  action stepUseNewest = {
    nondet s = 0.to(2).oneOf()
    nondet d = 0.to(2).oneOf()
    any { others(s, d), closeWithNewest }
  }
  // もう払った額が決まらなくなったら、決まる前に引く。
  action closeTakingBack = all {
    closing < month, listed, nondet a = got.oneOf()
    all { a.ver == lists.get(closing), statements' = statements.append(a.sale - a.undecided - billed) },
    keepRefund, got' = got, gotLists' = gotLists, skipped' = skipped,
  }
  action stepTakeBack = {
    nondet s = 0.to(2).oneOf()
    nondet d = 0.to(2).oneOf()
    any { others(s, d), closeTakingBack }
  }
  // いまの合計ではなく、変わった分だけを伝える。前の締めの後に決まった分のほかに、もう一度届いた分も足す。
  def before(a: Answer): Answer = if (a.ver == 1) FIRST else sent.filter(b => b.ver == a.ver - 1).fold(FIRST, (_, b) => b)
  def change(a: Answer): int = if (a.ver == 0) 0 else (a.sale - a.undecided) - (before(a).sale - before(a).undecided)
  action closeAdding = all {
    closing < month, listed, 1.to(lists.get(closing)).forall(v => got.exists(a => a.ver == v)), nondet again = (if (closing == 0) Set(Set()) else got.powerset()).oneOf()
    val since = again.union(got.filter(a => a.ver <= lists.get(closing) and (closing == 0 or a.ver > lists.get(closing - 1))))
    statements' = statements.append((if (closing == 0) FIRST.sale else 0) + since.fold(0, (sum, a) => sum + change(a))),
    keepRefund, got' = got, gotLists' = gotLists, skipped' = skipped,
  }
  action stepAddChanges = {
    nondet s = 0.to(2).oneOf()
    nondet d = 0.to(2).oneOf()
    any { others(s, d), closeAdding }
  }
  // 20日に答えを確かめられなくても、予約を外さず、届いている答えで払う。
  action stepPayOnTwentieth = {
    nondet s = 0.to(2).oneOf()
    nondet d = 0.to(2).oneOf()
    any { others(s, d), close, all { closing < month, not(listed), nondet a = got.oneOf() all { a.ver == newest, writeStatement(a) } } }
  }
  // 前提を外す。一覧に、最後の答えが載っていない。
  action midnightMissing = all {
    month < MONTHS, month' = month + 1, lists' = lists.put(month, if (truth.ver > 0) truth.ver - 1 else 0), payable' = payable.append(truth.sale - truth.undecided),
    saleAt' = saleAt.append(truth.sale), truth' = truth, sent' = sent, keepPayout,
  }
  action stepListMissing = {
    nondet s = 0.to(2).oneOf()
    nondet d = 0.to(2).oneOf()
    any { answerWith(s, d), midnightMissing, receiveAny, receiveListAny, close, same }
  }
}
