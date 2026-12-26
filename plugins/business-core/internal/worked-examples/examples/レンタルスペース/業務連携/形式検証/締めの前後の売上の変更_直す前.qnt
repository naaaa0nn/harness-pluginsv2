// 締める前後に売上が変わり、答えが遅れて届く（直す前）。
// 確かめる決まり：売上の変更を締めに入れるまでの業務連携の「業務領域間で満たす不変条件」。
// 金額の単位と、捨てたものは「締めの前後の売上の変更.qnt」と同じである。違うのは、下の五つの形だけである。
//
//   既定の step          一覧を待たず、届いている答えのうち、いちばん後のものですぐに締める
//   stepAddChanges       いまの合計ではなく、変わった分だけを伝え、届くたびに足す
//   stepLastArrived      一覧は待つが、何度目かを見ず、届いている答えのどれかで締める
//   stepUseNewest        一覧は待つが、0時の後に決めた答えでも、届いていれば使う
//   stepTakeBack         もう払った額が争いになったら、決まる前に引く
//
//   quint verify "締めの前後の売上の変更_直す前.qnt" --backend=tlc --invariants disputedIsHeldBack → 違反。争っている額を払う
//   quint verify "締めの前後の売上の変更_直す前.qnt" --backend=tlc --step=stepAddChanges --invariants billedOnce → 違反。同じ減額を二度引く
//   quint verify "締めの前後の売上の変更_直す前.qnt" --backend=tlc --step=stepLastArrived --invariants disputedIsHeldBack → 違反
//   quint verify "締めの前後の売上の変更_直す前.qnt" --backend=tlc --step=stepUseNewest --invariants billedOnce → 違反。0時の後の決定が、前の月に入る
//   quint verify "締めの前後の売上の変更_直す前.qnt" --backend=tlc --step=stepTakeBack --invariants paidStaysUntilDecided → 違反。決まる前に、払った額を引く
module sales_payout {
  // 何度目の答えか、売上、争っている額
  type Answer = { ver: int, sale: int, disputed: int }
  pure val MONTHS = 3    // 締めの回数。探索のための上限で、業務の上限ではない
  pure val LAST = 2      // 答えが変わる回数。同じく探索のための上限である
  pure val FIRST: Answer = { ver: 0, sale: 2, disputed: 0 }   // 約束どおりの利用料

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
  var payable: List[int]       // 締めごとの、0時の時点での、売上から争っている額を引いた額
  var saleAt: List[int]        // 締めごとの、0時の時点での売上
  var skipped: Set[int]        // 答えを確かめられず、この予約を外した締め
  var pending: int             // 変わった分だけを伝える形で、まだ明細に入れていない合計

  action init = all {
    truth' = FIRST, month' = 0, sent' = Set(), lists' = Map(), got' = Set(FIRST), gotLists' = Set(),
    statements' = List(), payable' = List(), saleAt' = List(), skipped' = Set(), pending' = 2,
  }
  action keepRefund = all { truth' = truth, month' = month, sent' = sent, lists' = lists, payable' = payable, saleAt' = saleAt }
  action keepPayout = all { got' = got, gotLists' = gotLists, statements' = statements, skipped' = skipped, pending' = pending }
  action same = all { keepRefund, keepPayout }

  // 返金と請求の側。相手が締めたかは見ない。
  action answerWith(s: int, d: int): bool = all {
    truth.ver < LAST, month < MONTHS, d <= s, s != truth.sale or d != truth.disputed,
    val a: Answer = { ver: truth.ver + 1, sale: s, disputed: d }
    all { truth' = a, sent' = sent.union(Set(a)) },
    month' = month, lists' = lists, payable' = payable, saleAt' = saleAt, keepPayout,
  }
  // 締める日の0時になる。前の日までに出した答えの一覧を伝える。
  action midnight = all {
    month < MONTHS, month' = month + 1, lists' = lists.put(month, truth.ver), payable' = payable.append(truth.sale - truth.disputed),
    saleAt' = saleAt.append(truth.sale),
    truth' = truth, sent' = sent, keepPayout,
  }

  // 貸す人への精算の側。
  action receive(a: Answer): bool = all {
    sent.contains(a), got' = got.union(Set(a)), keepRefund,
    gotLists' = gotLists, statements' = statements, skipped' = skipped, pending' = pending,
  }
  action receiveList(m: int): bool = all {
    lists.keys().contains(m), gotLists' = gotLists.union(Set(m)), keepRefund,
    got' = got, statements' = statements, skipped' = skipped, pending' = pending,
  }
  val closing = statements.length()                          // 次に締める回
  val billed = statements.foldl(0, (sum, x) => sum + x)      // これまでの明細に入れた売上
  // 争っていない額まで足す。もう払った額が争いになっただけなら引かず、いまの売上を超えた分だけを引く。
  pure def adjustment(a: Answer, already: int): int =
    if (already < a.sale - a.disputed) a.sale - a.disputed - already
    else if (already > a.sale) a.sale - already else 0
  action writeStatement(a: Answer): bool = all {
    statements' = statements.append(adjustment(a, billed)), keepRefund,
    got' = got, gotLists' = gotLists, skipped' = skipped, pending' = pending,
  }
  action receiveAny = all { sent != Set(), nondet a = sent.oneOf() receive(a) }
  action receiveListAny = all { month > 0, nondet m = lists.keys().oneOf() receiveList(m) }
  val newest = got.fold(0, (top, a) => if (a.ver > top) a.ver else top)
  val listed = gotLists.contains(closing) and got.exists(a => a.ver == lists.get(closing))
  action refundStep = {
    nondet s = 0.to(2).oneOf()
    nondet d = 0.to(2).oneOf()
    any { answerWith(s, d), midnight, same }
  }
  // 0時を過ぎたら、届いている答えだけで締める。
  action closeAtOnce = all { closing < month, nondet a = got.oneOf() all { a.ver == newest, writeStatement(a) } }
  action step = any { refundStep, receiveAny, closeAtOnce }

  action closeWithAny = all { closing < month, listed, nondet a = got.oneOf() writeStatement(a) }
  action stepLastArrived = any { refundStep, receiveAny, receiveListAny, closeWithAny }
  action closeWithNewest = all { closing < month, listed, nondet a = got.oneOf() all { a.ver == newest, writeStatement(a) } }
  action stepUseNewest = any { refundStep, receiveAny, receiveListAny, closeWithNewest }

  // 払った額かどうかを見ずに、争っている額をいつも引く。
  action closeTakingBack = all {
    closing < month, listed,
    nondet a = got.oneOf()
    all { a.ver == lists.get(closing), statements' = statements.append(a.sale - a.disputed - billed) },
    keepRefund, got' = got, gotLists' = gotLists, skipped' = skipped, pending' = pending,
  }
  action stepTakeBack = any { refundStep, receiveAny, receiveListAny, closeTakingBack }

  // 変わった分だけを足す。すでに受け取った知らせかは、区別できない。
  def before(a: Answer): Answer = if (a.ver == 1) FIRST else sent.filter(b => b.ver == a.ver - 1).fold(FIRST, (_, b) => b)
  action addChange(a: Answer): bool = all {
    sent.contains(a), pending > -4, pending < 4,
    pending' = pending + (a.sale - a.disputed) - (before(a).sale - before(a).disputed),
    got' = got.union(Set(a)), keepRefund, gotLists' = gotLists, statements' = statements, skipped' = skipped,
  }
  action addAny = all { sent != Set(), nondet a = sent.oneOf() addChange(a) }
  action closePending = all {
    closing < month, listed, statements' = statements.append(pending), pending' = 0, keepRefund,
    got' = got, gotLists' = gotLists, skipped' = skipped,
  }
  action stepAddChanges = any { refundStep, addAny, receiveListAny, closePending }

  pure def total(xs: List[int]): int = xs.foldl(0, (sum, x) => sum + x)
  // 締めるたびに、それまでの明細の合計が、0時の時点で、争っていない額以上、売上以下である。外した締めでは、何も動かない。
  val billedOnce = statements.indices().forall(i =>
    if (skipped.contains(i)) statements[i] == 0
    else total(statements.slice(0, i + 1)) >= payable[i] and total(statements.slice(0, i + 1)) <= saleAt[i])
  // 売上を足した締めでは、合計が、0時の時点で争っていない額を超えない。
  val disputedIsHeldBack = statements.indices().forall(i => statements[i] > 0 implies total(statements.slice(0, i + 1)) <= payable[i])
  // 払った額を引くのは、いまの売上が、払った額より少ないと決まったときだけである。
  val paidStaysUntilDecided = statements.indices().forall(i => statements[i] < 0 implies total(statements.slice(0, i + 1)) == saleAt[i])

}
