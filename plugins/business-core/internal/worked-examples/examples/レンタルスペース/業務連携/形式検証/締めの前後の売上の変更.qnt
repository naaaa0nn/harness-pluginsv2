// 締める前後に売上が変わり、答えが遅れて届く（直した後）。
// 確かめる決まり：売上の変更を締めに入れるまでの業務連携の「業務領域間で満たす不変条件」。
//
// 予約は一つで、約束どおりの売上は2である。1は、争いの対象になりうる分の一つに当たる。
// 捨てたもの：仲介手数料と端数、貸す人への請求、破損の額、増減の理由、ほかの予約。
// 二つの業務領域は、互いの変数を読まない。貸す人への精算が知るのは、届いた答えと届いた一覧だけである。
// 送った答えと一覧は消えずに残るので、いつでも、何度でも、どの順でも届きうる。
//
//   安全性 disputedIsHeldBack 争っている額を、明細に入れない
//   安全性 billedOnce         決まった額は、入れるべき締めに一度だけ入る
//   安全性 paidStaysUntilDecided 払った額が争いになっただけでは、引かない
//   収束   everyMonthCloses   どの月の締めも、いつか終わる
//
//   quint verify "締めの前後の売上の変更.qnt" --backend=tlc --invariants disputedIsHeldBack billedOnce paidStaysUntilDecided → 違反なし
//   quint verify "締めの前後の売上の変更.qnt" --backend=tlc --temporal everyMonthCloses → 違反なし。知らせが届くことを前提にしない
//   quint verify "締めの前後の売上の変更.qnt" --backend=tlc --temporal closesWithoutTwentieth → 違反。答えが届かなければ、締めが終わらない
//   quint verify "締めの前後の売上の変更.qnt" --backend=tlc --temporal closesIfAllArrive → 違反なし。20日の決まりが無くても、知らせがすべて届けば終わる
//   quint verify "締めの前後の売上の変更.qnt" --backend=tlc --temporal neverSkipped → 違反。外して締める場面は起きる
//   quint test "締めの前後の売上の変更.qnt" → 場面に届く例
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

  action init = all {
    truth' = FIRST, month' = 0, sent' = Set(), lists' = Map(), got' = Set(FIRST), gotLists' = Set(),
    statements' = List(), payable' = List(), saleAt' = List(), skipped' = Set(),
  }
  action keepRefund = all { truth' = truth, month' = month, sent' = sent, lists' = lists, payable' = payable, saleAt' = saleAt }
  action keepPayout = all { got' = got, gotLists' = gotLists, statements' = statements, skipped' = skipped }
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
    gotLists' = gotLists, statements' = statements, skipped' = skipped,
  }
  action receiveList(m: int): bool = all {
    lists.keys().contains(m), gotLists' = gotLists.union(Set(m)), keepRefund,
    got' = got, statements' = statements, skipped' = skipped,
  }
  val closing = statements.length()                          // 次に締める回
  val billed = statements.foldl(0, (sum, x) => sum + x)      // これまでの明細に入れた売上
  // 争っていない額まで足す。もう払った額が争いになっただけなら引かず、いまの売上を超えた分だけを引く。
  pure def adjustment(a: Answer, already: int): int =
    if (already < a.sale - a.disputed) a.sale - a.disputed - already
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
  action step = {
    nondet s = 0.to(2).oneOf()
    nondet d = 0.to(2).oneOf()
    any { answerWith(s, d), midnight, receiveAny, receiveListAny, close, closeOnTwentieth, same }
  }

  pure def total(xs: List[int]): int = xs.foldl(0, (sum, x) => sum + x)
  // 締めるたびに、それまでの明細の合計が、0時の時点で、争っていない額以上、売上以下である。外した締めでは、何も動かない。
  val billedOnce = statements.indices().forall(i =>
    if (skipped.contains(i)) statements[i] == 0
    else total(statements.slice(0, i + 1)) >= payable[i] and total(statements.slice(0, i + 1)) <= saleAt[i])
  // 売上を足した締めでは、合計が、0時の時点で争っていない額を超えない。
  val disputedIsHeldBack = statements.indices().forall(i => statements[i] > 0 implies total(statements.slice(0, i + 1)) <= payable[i])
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

  pure def ans(v: int, s: int, d: int): Answer = { ver: v, sale: s, disputed: d }
  // 滝沢：争っている分を外して締め、決まった分を次の締めで足す。
  run decidedAfterClosingTest =
    init.then(answerWith(2, 1)).then(receive(ans(1, 2, 1))).then(midnight).then(receiveList(0)).then(close)
      .expect(statements == List(1)).then(answerWith(2, 0)).then(receive(ans(2, 2, 0))).then(midnight).then(receiveList(1)).then(close)
      .expect(statements == List(1, 1))
  // 一覧にある答えが届くまで、締めない。
  run waitsForAnswerTest = init.then(answerWith(2, 1)).then(midnight).then(receiveList(0)).then(close).fail()
  // 0時の後に決めた答えが先に届いても、その締めには使わない。
  run decidedAtMidnightTest =
    init.then(answerWith(2, 1)).then(receive(ans(1, 2, 1))).then(midnight).then(answerWith(1, 0)).then(receive(ans(2, 1, 0)))
      .then(receiveList(0)).then(close).expect(statements == List(1) and payable == List(1))
  // 沢渡：払った後に減る。次の締めで引く。
  run reducedAfterPaidTest =
    init.then(midnight).then(receiveList(0)).then(close).then(answerWith(1, 0)).then(receive(ans(1, 1, 0)))
      .then(midnight).then(receiveList(1)).then(close).expect(statements == List(2, -1))
  // 沢渡の誤りを、締める時にまだ調べている。払った分は引かず、決まってから引く。
  run disputedAfterPaidTest =
    init.then(midnight).then(receiveList(0)).then(close).then(answerWith(2, 1)).then(receive(ans(1, 2, 1))).then(midnight)
      .then(receiveList(1)).then(close).expect(statements == List(2, 0)).then(answerWith(1, 0)).then(receive(ans(2, 1, 0))).then(midnight)
      .then(receiveList(2)).then(close).expect(statements == List(2, 0, -1))
  // 20日に外した分は、次の締めで一度だけ入る。
  run skippedThenPaidTest =
    init.then(answerWith(2, 1)).then(midnight).then(closeOnTwentieth).expect(statements == List(0))
      .then(receive(ans(1, 2, 1))).then(midnight).then(receiveList(1)).then(close).expect(statements == List(0, 1))
  // 同じ答えがもう一度届き、前の答えが遅れて届いても、金額は変わらない。
  run againAndSwappedTest =
    init.then(answerWith(2, 1)).then(answerWith(1, 0)).then(receive(ans(2, 1, 0))).then(receive(ans(1, 2, 1))).then(receive(ans(2, 1, 0)))
      .then(midnight).then(receiveList(0)).then(close).expect(statements == List(1))
}
