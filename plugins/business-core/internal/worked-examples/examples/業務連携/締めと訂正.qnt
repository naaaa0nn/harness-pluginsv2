// 締めと訂正のすれ違い（直した後）。
// 確かめる決まり：運賃と待機料の訂正を請求に収める業務連携の「またいで満たす不変条件」。
//
// 捨てたもの：何を数えたか、単価、荷主、暦の日付。どの業務領域も、確定した額と状態だけを持つ。
// 一つの便の一つの摘要だけを見る。ほかの便の額は、この便の額を変えないからである。
//
// 月分は、今の月 cur、まだ締めうる前の月 prev、締めた月の三つで表す。月が進むと cur が prev になる。
// 荷主にほかの行があるかは置かない。月分は、荷主の行の有無に依らず進むからである。
//
// 金額の単位と符号：単位は円の代わりの小さな整数。額は 0 以上。
//   差額だけが負になりうる。増額は正、減額は負で、額と同じ向きに足す。
//
// 未決の写し方：受付中の月分が二つあるとき、差額をどちらに立てるかは決まっていない。
//   どちらも選べるようにしてある。違反が出なければ、どちらに決まっても性質は崩れない。
//
// 三つの性質は、別々に破れる。
//   安全性 closedUnchanged  締めた請求の額が書き換わらない
//   保存   conserved        今の額が、締めた請求と受付中の請求の合計に等しい。最新の知らせが届く途中なら除く
//   収束   settles          いつか、請求の合計が今の額と等しくなり、そのまま保たれる
//
//   quint verify "締めと訂正.qnt" --backend=tlc --invariants closedUnchanged conserved   → 違反なし
//   quint verify "締めと訂正.qnt" --backend=tlc --temporal settles                       → 違反なし
//   quint verify "締めと訂正.qnt" --backend=tlc --temporal settlesWithoutArrival         → 違反。知らせが届かず、請求が古い額のまま残る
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
  var own: str                 // この額の月分。"cur"、"prev"、"closed"
  var prevOpen: bool           // 前の月分が、まだ締まっていない
  var place: str               // 受付中の行がある月分。"none"、"cur"、"prev"
  var line: int                // その行の額
  var closedSum: int           // 締めた請求に立っている額の合計
  // 荷主に渡した額の控え。締めるときにだけ増える。
  var issuedSum: int

  action init = all {
    fareAmount' = 0, fareRev' = 0, notices' = Set(), seenRev' = 0,
    own' = "cur", prevOpen' = false, place' = "none", line' = 0, closedSum' = 0, issuedSum' = 0,
  }

  action keepFare = all { fareAmount' = fareAmount, fareRev' = fareRev }
  action keepMonths = all { own' = own, prevOpen' = prevOpen }
  action keepClosed = all { closedSum' = closedSum, issuedSum' = issuedSum }

  // 運賃・待機料の側が、額を確定するか訂正する。締めたかどうかは見えない。
  action settleAt(amount: int): bool = all {
    fareRev < LAST_REV, amount != fareAmount,
    fareAmount' = amount, fareRev' = fareRev + 1,
    notices' = notices.union(Set({ rev: fareRev + 1, amount: amount })),
    seenRev' = seenRev, place' = place, line' = line, keepMonths, keepClosed,
  }
  action settle = { nondet amount = AMOUNTS.oneOf() settleAt(amount) }

  // 計上の側が知らせを受け取る。again が true なら、同じ知らせがもう一度届きうる。
  // 額の月分が受付中ならそこへ、締まっていれば、今ある差額の行か、later が示す受付中の月分へ立てる。
  action receiveOne(n: Notice, later: str, again: bool): bool = {
    val isNew = n.rev > seenRev
    all {
      notices.contains(n),
      later == "cur" or prevOpen,
      notices' = if (again) notices else notices.exclude(Set(n)),
      seenRev' = if (isNew) n.rev else seenRev,
      place' = if (not(isNew)) place else if (own != "closed") own else if (place != "none") place else later,
      line' = if (isNew) n.amount - closedSum else line,
      keepFare, keepMonths, keepClosed,
    }
  }
  action receiveAny(again: bool): bool = all {
    notices != Set(),
    nondet n = notices.oneOf()
    nondet later = Set("cur", "prev").oneOf()
    receiveOne(n, later, again)
  }
  action receive = receiveAny(false)
  action receiveAgain = receiveAny(true)

  // 月が進む。前の月分を締めるまで、次へは進まない。
  action monthEnds = all {
    not(prevOpen), prevOpen' = true,
    own' = if (own == "cur") "prev" else own,
    place' = if (place == "cur") "prev" else place,
    line' = line, notices' = notices, seenRev' = seenRev, keepFare, keepClosed,
  }

  action close = all {
    prevOpen, prevOpen' = false,
    own' = if (own == "prev") "closed" else own,
    place' = if (place == "prev") "none" else place,
    line' = if (place == "prev") 0 else line,
    closedSum' = if (place == "prev") closedSum + line else closedSum,
    issuedSum' = if (place == "prev") issuedSum + line else issuedSum,
    notices' = notices, seenRev' = seenRev, keepFare,
  }

  action stutter = all {
    notices' = notices, seenRev' = seenRev, place' = place, line' = line, keepFare, keepMonths, keepClosed,
  }

  action step = any { settle, receive, receiveAgain, monthEnds, close, stutter }

  // わざと壊した一歩：月分が締まった後に、締めた請求の額を直してしまう。
  action rewriteClosed = all {
    own == "closed", notices != Set(),
    nondet n = notices.oneOf()
    all {
      n.rev > seenRev,
      notices' = notices.exclude(Set(n)), seenRev' = n.rev,
      closedSum' = n.amount, issuedSum' = issuedSum,
      place' = place, line' = line, keepFare, keepMonths,
    }
  }
  action stepRewriteClosed = any { settle, receive, rewriteClosed, monthEnds, close, stutter }

  // 安全性
  val closedUnchanged = closedSum == issuedSum
  // 保存
  val latestOnTheWay = notices.exists(n => n.rev == fareRev)
  val conserved = latestOnTheWay or fareAmount == closedSum + line

  // 収束。前提は二つである。
  //   前提1 届く途中の知らせは、いつか計上に届く。業務連携の未決に当たる。
  //   前提2 訂正は、いつか止まる。LAST_REV がこれを置いている。
  val settled = fareAmount == closedSum + line
  temporal noticesArrive = weakFair(receive, (notices, seenRev, place, line))
  temporal settles = noticesArrive implies eventually(always(settled))
  temporal settlesWithoutArrival = eventually(always(settled))

  // 前件に届く例
  // 締めた後の減額が、受付中の月分に差額で立ち、そのまま締まる。
  run reductionPostsLaterTest =
    init.then(settleAt(2)).then(receiveOne({ rev: 1, amount: 2 }, "cur", false)).then(monthEnds).then(close)
      .then(settleAt(1)).then(receiveOne({ rev: 2, amount: 1 }, "cur", false))
      .expect(line == -1 and closedSum == 2 and place == "cur")
      .then(monthEnds).then(close).expect(closedSum == 1 and conserved)
  // 確定が締めに間に合わず、初めての額が全額、後の月分に立つ。
  run firstAmountMissesClosingTest =
    init.then(settleAt(2)).then(monthEnds).then(close)
      .then(receiveOne({ rev: 1, amount: 2 }, "cur", false)).expect(line == 2 and closedSum == 0 and own == "closed")
  // 受付中の月分が二つあり、差額を前の月分に立てる。
  run twoOpenMonthsTest =
    init.then(settleAt(2)).then(receiveOne({ rev: 1, amount: 2 }, "cur", false)).then(monthEnds).then(close)
      .then(monthEnds).then(settleAt(1)).then(receiveOne({ rev: 2, amount: 1 }, "prev", false))
      .expect(place == "prev" and line == -1)
  // 二回目の訂正が先に届き、古い知らせは後から届いても使わない。
  run olderNoticeIsIgnoredTest =
    init.then(settleAt(2)).then(settleAt(1))
      .then(receiveOne({ rev: 2, amount: 1 }, "cur", false))
      .then(receiveOne({ rev: 1, amount: 2 }, "cur", false)).expect(line == 1)
  // 同じ知らせがもう一度届いても、差額は二重にならない。
  run repeatedNoticeIsHarmlessTest =
    init.then(settleAt(2)).then(monthEnds).then(close)
      .then(receiveOne({ rev: 1, amount: 2 }, "cur", true))
      .then(receiveOne({ rev: 1, amount: 2 }, "cur", false)).expect(line == 2)
}
