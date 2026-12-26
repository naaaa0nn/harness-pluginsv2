// 締めと訂正のすれ違い（直した後）。
// 確かめる決まり：運賃と待機料の訂正を請求に収める業務連携の「またいで満たす不変条件」。
//
// 捨てたもの：何を数えたか、単価、何月分か、締め日。どの業務領域も、確定した額と状態だけを持つ。
// 一つの便の一つの摘要だけを見る。ほかの便の額は、この便の額を変えないからである。
//
// 金額の単位と符号：単位は円の代わりの小さな整数。額は 0 以上。
//   差額だけが負になりうる。増額は正、減額は負で、額と同じ向きに足す。
//
// 三つの性質は、別々に破れる。
//   安全性 closedUnchanged  締めた請求の額が書き換わらない
//   保存   conserved        今の額が、締めた請求・受付中の請求・差額待ちの合計に等しい。最新の知らせが届く途中なら除く
//   収束   settles          いつか、差額待ちも届く途中の知らせも無くなり、そのまま保たれる
//
//   quint verify "締めと訂正.qnt" --backend=tlc --invariants closedUnchanged conserved   → 違反なし
//   quint verify "締めと訂正.qnt" --backend=tlc --temporal settles                       → 違反なし
//   quint verify "締めと訂正.qnt" --backend=tlc --temporal settlesWithoutNextInvoice     → 違反。差額待ちのまま残る
//   quint run "締めと訂正.qnt" --step=stepRewriteClosed --invariant=closedUnchanged      → 違反（わざと壊した一歩）
//   quint test "締めと訂正.qnt"                                                          → 前件に届く例
module billing_seam {
  type Notice = { rev: int, amount: int }
  pure val AMOUNTS: Set[int] = 0.to(2)
  // 調べる訂正の回数の上限。業務の上限ではない。
  pure val LAST_REV: int = 3

  // 運賃・待機料の側
  var fareAmount: int          // 今の額
  var fareRev: int             // 確定の順番
  // 届く途中。集合なので、どの順にも届く。
  var notices: Set[Notice]
  // 計上の側。運賃の側の変数は、どの一歩も読まない。
  var seenRev: int             // 受け取った中で最も新しい順番
  var isOpen: bool             // この荷主に、受付中の請求がある
  var openLine: int            // 受付中の請求に立てた額
  var closedSum: int           // 締めた請求に立っている額の合計
  var waiting: int             // 差額待ち
  // 荷主に渡した額の控え。締めるときにだけ増える。
  var issuedSum: int

  action init = all {
    fareAmount' = 0, fareRev' = 0, notices' = Set(), seenRev' = 0,
    isOpen' = true, openLine' = 0, closedSum' = 0, waiting' = 0, issuedSum' = 0,
  }

  action keepFare = all { fareAmount' = fareAmount, fareRev' = fareRev }
  action keepClosed = all { closedSum' = closedSum, issuedSum' = issuedSum }

  // 運賃・待機料の側が、額を確定するか訂正する。締めたかどうかは見えない。
  action settleAt(amount: int): bool = all {
    fareRev < LAST_REV, amount != fareAmount,
    fareAmount' = amount, fareRev' = fareRev + 1,
    notices' = notices.union(Set({ rev: fareRev + 1, amount: amount })),
    seenRev' = seenRev, isOpen' = isOpen, openLine' = openLine, waiting' = waiting, keepClosed,
  }
  action settle = { nondet amount = AMOUNTS.oneOf() settleAt(amount) }

  // 計上の側が知らせを受け取る。again が true なら、同じ知らせがもう一度届きうる。
  action receiveOne(n: Notice, again: bool): bool = {
    val isNew = n.rev > seenRev
    val gap = n.amount - closedSum
    all {
      notices.contains(n),
      notices' = if (again) notices else notices.exclude(Set(n)),
      seenRev' = if (isNew) n.rev else seenRev,
      openLine' = if (isNew and isOpen) gap else openLine,
      waiting' = if (isNew and not(isOpen)) gap else waiting,
      isOpen' = isOpen, keepFare, keepClosed,
    }
  }
  action receive = all { notices != Set(), { nondet n = notices.oneOf() receiveOne(n, false) } }
  action receiveAgain = all { notices != Set(), { nondet n = notices.oneOf() receiveOne(n, true) } }

  action close = all {
    isOpen, isOpen' = false,
    closedSum' = closedSum + openLine, issuedSum' = issuedSum + openLine, openLine' = 0,
    waiting' = waiting, notices' = notices, seenRev' = seenRev, keepFare,
  }

  // その荷主に次の請求が立つ。待っていた差額が載る。
  action openNext = all {
    not(isOpen), isOpen' = true,
    openLine' = waiting, waiting' = 0,
    notices' = notices, seenRev' = seenRev, keepFare, keepClosed,
  }

  action stutter = all {
    notices' = notices, seenRev' = seenRev, isOpen' = isOpen,
    openLine' = openLine, waiting' = waiting, keepFare, keepClosed,
  }

  action step = any { settle, receive, receiveAgain, close, openNext, stutter }

  // わざと壊した一歩：受付中の請求が無いとき、締めた請求の額を直してしまう。
  action rewriteClosed = all {
    not(isOpen), notices != Set(),
    nondet n = notices.oneOf()
    all {
      n.rev > seenRev,
      notices' = notices.exclude(Set(n)), seenRev' = n.rev,
      closedSum' = n.amount, issuedSum' = issuedSum,
      waiting' = 0, openLine' = openLine, isOpen' = isOpen, keepFare,
    }
  }
  action stepRewriteClosed = any { settle, rewriteClosed, close, openNext, stutter }

  // 安全性
  val closedUnchanged = closedSum == issuedSum
  // 保存
  val latestOnTheWay = notices.exists(n => n.rev == fareRev)
  val conserved = latestOnTheWay or fareAmount == closedSum + openLine + waiting

  // 収束。前提は二つで、どちらも業務連携の未決に当たる。
  //   前提1 届く途中の知らせは、いつか計上に届く。
  //   前提2 その荷主に、いつか次の請求が立つ。
  val settled = waiting == 0 and notices == Set()
  temporal noticesArrive = weakFair(receive, (notices, seenRev, openLine, waiting))
  temporal nextInvoiceComes = weakFair(openNext, (isOpen, openLine, waiting))
  temporal settles = (noticesArrive and nextInvoiceComes) implies eventually(always(settled))
  temporal settlesWithoutNextInvoice = noticesArrive implies eventually(always(settled))

  // 前件に届く例
  // 締めた後の減額が差額待ちになり、次の請求に載る。
  run reductionWaitsThenPostsTest =
    init.then(settleAt(2)).then(receive).then(close)
      .then(settleAt(1)).then(receive).expect(waiting == -1 and closedSum == 2)
      .then(openNext).expect(waiting == 0 and openLine == -1)
      .then(close).expect(closedSum == 1 and conserved)
  // 確定が締めに間に合わず、初めての額が全額そのまま待つ。
  run firstAmountMissesClosingTest =
    init.then(settleAt(2)).then(close).then(receive).expect(waiting == 2 and closedSum == 0)
  // 二回目の訂正が先に届き、古い知らせは後から届いても使わない。
  run olderNoticeIsIgnoredTest =
    init.then(settleAt(2)).then(settleAt(1))
      .then(receiveOne({ rev: 2, amount: 1 }, false))
      .then(receiveOne({ rev: 1, amount: 2 }, false)).expect(openLine == 1)
  // 同じ知らせがもう一度届いても、差額は二重にならない。
  run repeatedNoticeIsHarmlessTest =
    init.then(settleAt(2)).then(close)
      .then(receiveOne({ rev: 1, amount: 2 }, true))
      .then(receiveOne({ rev: 1, amount: 2 }, false)).expect(waiting == 2)
}
