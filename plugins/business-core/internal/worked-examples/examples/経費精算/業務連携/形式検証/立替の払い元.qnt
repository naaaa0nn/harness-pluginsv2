// 立替を返す前後に、誰のお金で払ったかの答えが変わる（直した後）。
// 確かめる決まり：立替の払い元の業務連携の「業務領域間で満たす不変条件」。
//
// 捨てたもの：日付、ほかの立替、事業分の金額、取引先の負担。立替は一件で、金額の全額を一度に動かす。
// 二つの業務領域は、互いの変数を読まない。立替の精算が知るのは、届いた答えと、自分が動かしたお金だけである。
// 知らせは、遅れる、順が入れ替わる、もう一度届くことがある。送った知らせは消えずに残るので、receiveAny で何度でも選ばれる。
//
//   quint verify "立替の払い元.qnt" --backend=tlc --invariants neverPaidTwice claimMatchesMoney claimMatchesAnswer paidWithGrounds → 違反なし
//   quint verify "立替の払い元.qnt" --backend=tlc --temporal settles                 → 違反なし
//   quint verify "立替の払い元.qnt" --backend=tlc --temporal settlesWithoutNotices   → 違反。答えが届かないまま残る
//   quint verify "立替の払い元.qnt" --backend=tlc --temporal settlesWithoutThirty    → 違反。確かめている立替が残り続ける
//   quint verify "立替の払い元.qnt" --backend=tlc --temporal settlesWithoutPaying    → 違反。認めた立替が、返されないまま残る
//   quint verify "立替の払い元.qnt" --backend=tlc --temporal settlesWithoutAsking    → 違反。返しすぎを伝えなければ、残り続ける
//   quint verify "立替の払い元.qnt" --backend=tlc --temporal settlesWithoutGivingUp  → 違反。相良が返さなければ、返しすぎが残り続ける
//   quint verify "立替の払い元.qnt" --backend=tlc --temporal neverOwing              → 違反。前提がすべて成り立っても、返しすぎは起きる
//   quint verify "立替の払い元.qnt" --backend=tlc --step=stepWithEarlyTransfer --invariants neverPaidTwice claimMatchesMoney claimMatchesAnswer → 違反なし
//   quint verify "立替の払い元.qnt" --backend=tlc --step=stepWithEarlyTransfer --temporal settles → 違反なし
//   quint test "立替の払い元.qnt"                                                   → 前件に届く例
module advance_payer {
  type Notice = (int, str)   // 何度目の答えかと、誰のお金か
  pure val PAYERS: Set[str] = Set("own", "card", "unclear")   // 相良のお金、事業のカード、払い元が未定（明細が届いていない間を含む）
  pure val LAST = 4                                             // 探索のための上限。業務の上限ではない

  // 支払いの確認の側
  var judged: str
  var turn: int
  var sent: Set[Notice]
  // 立替の精算の側
  var known: str
  var seen: int
  var claim: str         // checking 確かめている、approved 認めた、repaid 返した、refused 返さない、owing 返しすぎ、forgiven あきらめた
  var paid: int          // 相良に振り込んだ回数
  var back: int          // 相良から戻った回数
  var asked: bool        // 返してほしいと伝え、相良がこれから振り込みうる
  var paidAfter: str     // 最後に振り込んだ根拠。検査のためだけに持つ

  action init = all {
    judged' = "unclear", turn' = 0, sent' = Set(), known' = "unclear", seen' = 0, claim' = "checking",
    paid' = 0, back' = 0, asked' = false, paidAfter' = "none",
  }
  action keepMatching = all { judged' = judged, turn' = turn, sent' = sent }
  action keepMoney = all { paid' = paid, back' = back, asked' = asked, paidAfter' = paidAfter }
  action same = all { keepMatching, keepMoney, known' = known, seen' = seen, claim' = claim }
  val net = paid - back   // 相良の手元に残っている、払い戻しの件数

  // 支払いの確認の側。明細が届くか、槙野が答えるか、答えを直すたびに、新しい答えを知らせる。
  action judge(p: str): bool = all {
    turn < LAST, p != judged, judged' = p, turn' = turn + 1, sent' = sent.union(Set((turn + 1, p))),
    keepMoney, known' = known, seen' = seen, claim' = claim,
  }

  // 立替の精算の側。届いた答えと、自分が動かしたお金だけを見る。
  def claimFor(p: str, n: int): str =
    if (p == "unclear") "checking"
    else if (p == "own") (if (n == 1) "repaid" else "approved")
    else if (n == 0) "refused"
    else if (claim == "forgiven") "forgiven" else "owing"
  // 新しい答えだけを使う。前の答えが遅れて届くか、同じ答えがもう一度届いても、何も変えない。
  action receive(m: Notice): bool = all {
    sent.contains(m), keepMatching, keepMoney,
    known' = if (m._1 > seen) m._2 else known,
    seen' = if (m._1 > seen) m._1 else seen,
    claim' = if (m._1 > seen) claimFor(m._2, net) else claim,
  }
  // 30日待っても答えが出なければ、相良の申し出の額で認めたことにする。仕事に必要かが決まらない場合も、同じに扱う。
  action thirtyDaysPass = all {
    claim == "checking", claim' = if (net == 1) "repaid" else "approved",
    keepMatching, keepMoney, known' = known, seen' = seen,
  }
  action pay = all {
    claim == "approved", net == 0, paid' = paid + 1, claim' = "repaid", paidAfter' = if (known == "own") "own" else "thirty",
    keepMatching, back' = back, asked' = asked, known' = known, seen' = seen,
  }
  action ask = all {
    claim == "owing", not(asked), asked' = true,
    keepMatching, paid' = paid, back' = back, paidAfter' = paidAfter, known' = known, seen' = seen, claim' = claim,
  }
  // 相良が振り込む。伝えた後に答えが変わっていても、行き違いで届きうる。
  action giveBack = all {
    asked, net == 1, back' = back + 1, asked' = false, claim' = claimFor(known, 0),
    keepMatching, paid' = paid, paidAfter' = paidAfter, known' = known, seen' = seen,
  }
  // 90日たっても戻らなければ、槙野が損を引き受けると決める。
  action giveUp = all {
    claim == "owing", asked, claim' = "forgiven", keepMatching, keepMoney, known' = known, seen' = seen,
  }
  action receiveNew = all {
    sent.exists(m => m._1 > seen),
    nondet m = sent.oneOf()
    all { m._1 > seen, receive(m) }
  }
  action receiveAny = all { sent != Set(), nondet m = sent.oneOf() receive(m) }
  action step = {
    nondet p = PAYERS.oneOf()
    any { judge(p), receiveAny, thirtyDaysPass, pay, ask, giveBack, giveUp, same }
  }

  // 槙野が、確かめ終わるのを待たずに銀行で振り込む。決まりには反するが、起こりうる。振り込んだ事実は残す。
  action transferEarly = all {
    claim == "checking", net == 0, paid' = paid + 1, paidAfter' = "early", claim' = claim,
    keepMatching, back' = back, asked' = asked, known' = known, seen' = seen,
  }
  action stepWithEarlyTransfer = any { step, transferEarly }

  // 安全性：相良の手元に、払い戻しが二度分は残らない。
  val neverPaidTwice = net >= 0 and net <= 1
  // 内訳：申請の状態と、実際に動いたお金が合う。
  val claimMatchesMoney = and {
    Set("repaid", "owing", "forgiven").contains(claim) implies net == 1,
    Set("approved", "refused").contains(claim) implies net == 0,
  }
  // 一致：最後の答えが届いていれば、申請の状態は、その答えに合う。返しすぎは、見えないままにならない。
  val claimMatchesAnswer = seen == turn implies and {
    known == judged,
    judged == "card" implies Set("refused", "owing", "forgiven").contains(claim),
    judged == "own" implies Set("approved", "repaid").contains(claim),
  }
  // 根拠：返すのは、明細を確かめて相良のお金だと答えた後か、30日待った後だけである。
  val paidWithGrounds = paid > 0 implies Set("own", "thirty").contains(paidAfter)

  // 収束。相良が返すことは前提に置かない。答えが変わる回数には限りがある。
  val settled = seen == turn and Set("repaid", "refused", "forgiven").contains(claim)
  temporal noticesArrive = weakFair(receiveNew, (known, seen, claim))
  temporal waitingEnds = weakFair(thirtyDaysPass, claim)
  temporal approvedIsPaid = weakFair(pay, (paid, claim))
  temporal overpaidIsAsked = weakFair(ask, asked)
  temporal overpaidIsClosed = weakFair(giveUp, claim)
  temporal settles = (noticesArrive and waitingEnds and approvedIsPaid and overpaidIsAsked and overpaidIsClosed) implies eventually(always(settled))
  temporal settlesWithoutNotices = (waitingEnds and approvedIsPaid and overpaidIsAsked and overpaidIsClosed) implies eventually(always(settled))
  temporal settlesWithoutThirty = (noticesArrive and approvedIsPaid and overpaidIsAsked and overpaidIsClosed) implies eventually(always(settled))
  temporal settlesWithoutPaying = (noticesArrive and waitingEnds and overpaidIsAsked and overpaidIsClosed) implies eventually(always(settled))
  temporal settlesWithoutAsking = (noticesArrive and waitingEnds and approvedIsPaid and overpaidIsClosed) implies eventually(always(settled))
  temporal settlesWithoutGivingUp = (noticesArrive and waitingEnds and approvedIsPaid and overpaidIsAsked) implies eventually(always(settled))
  // settles が空でないことを確かめるための、誤った主張である。
  temporal neverOwing = (noticesArrive and waitingEnds and approvedIsPaid and overpaidIsAsked and overpaidIsClosed) implies always(claim != "owing")

  // 6月18日の試し刷り：未定の後、相良のお金だと分かり、返す。
  run ownMoneyTest = init.then(judge("own")).then(receive((1, "own"))).expect(claim == "approved").then(pay).expect(settled and net == 1)
  // 11月12日のトナー：カードの明細が先に分かれば、返さない。
  run cardKnownFirstTest = init.then(judge("card")).then(receive((1, "card"))).expect(claim == "refused" and settled).then(pay).fail()
  // 確かめている間は、返せない。
  run waitingTest = init.then(pay).fail()
  // 相良のお金だと答えて返した後に、カードの明細が見つかる。相良が返して片付く。
  run foundAfterPayingTest =
    init.then(judge("own")).then(receive((1, "own"))).then(pay).then(judge("card")).then(receive((2, "card"))).expect(claim == "owing")
      .then(ask).then(giveBack).expect(settled and net == 0 and claim == "refused")
  // 11月30日：確かめ終わる前に振り込み、12月4日にカードで払ったと分かる。
  run transferredEarlyTest =
    init.then(transferEarly).then(judge("card")).then(receive((1, "card"))).expect(claim == "owing").then(ask).then(giveBack).expect(settled and net == 0)
  // 返した後に払い元が未定へ戻り、30日たっても決まらない。返したままにする。
  run unclearAgainTest =
    init.then(judge("own")).then(receive((1, "own"))).then(pay).then(judge("unclear")).then(receive((2, "unclear"))).expect(claim == "checking")
      .then(thirtyDaysPass).expect(settled and claim == "repaid" and net == 1)
  // 30日待って返した後に、カードの明細が届き、返ってこない。
  run waitedThenGivenUpTest =
    init.then(thirtyDaysPass).then(pay).then(judge("card")).then(receive((1, "card"))).then(ask).then(giveUp).expect(settled and claim == "forgiven")
  // 返してほしいと伝えた後に、やはり相良のお金だったと分かる。相良の振込と行き違い、もう一度返す。
  run crossedTest =
    init.then(judge("own")).then(receive((1, "own"))).then(pay).then(judge("card")).then(receive((2, "card"))).then(ask)
      .then(judge("own")).then(receive((3, "own"))).expect(claim == "repaid").then(giveBack).expect(claim == "approved").then(pay).expect(settled and net == 1)
  // 新しい答えの後に、前の答えが遅れて届く。
  run swappedTest =
    init.then(judge("card")).then(judge("own")).then(receive((2, "own"))).then(receive((1, "card"))).expect(known == "own" and claim == "approved")
  // 同じ答えがもう一度届いても、もう一度は返さない。
  run sameAnswerAgainTest = init.then(judge("own")).then(receive((1, "own"))).then(pay).then(receive((1, "own"))).then(pay).fail()
}
