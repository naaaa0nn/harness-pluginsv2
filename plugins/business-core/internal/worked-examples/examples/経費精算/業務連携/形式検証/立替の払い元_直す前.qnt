// 立替を返す前後に、誰のお金で払ったかの答えが変わる（条件を外したもの）。
// 確かめる決まり、性質、捨てたものは「立替の払い元.qnt」と同じである。そこから、決まりを一つずつ外した形を並べる。
//
//   quint verify "立替の払い元_直す前.qnt" --backend=tlc --step=stepClosedOncePaid --invariants claimMatchesAnswer
//     → 違反。返した立替は片付いたとして後の答えを見ないと、返しすぎが見えないまま残る。
//   quint verify "立替の払い元_直す前.qnt" --backend=tlc --step=stepLatestArrival --invariants claimMatchesAnswer
//     → 違反。届いた順に使うと、前の答えが新しい答えを上書きする。
//   quint verify "立替の払い元_直す前.qnt" --backend=tlc --step=stepNewClaim --invariants neverPaidTwice
//     → 違反。答えが変わるたびに新しい立替として認めると、二度返す。
//   quint verify "立替の払い元_直す前.qnt" --backend=tlc --step=stepOnceRepaid --invariants claimMatchesMoney
//     → 違反。一度返したことだけを見ると、相良が戻した後に、返すべきお金を返さない。
//   quint verify "立替の払い元_直す前.qnt" --backend=tlc --step=stepPayUnchecked --invariants paidWithGrounds
//     → 違反。明細を確かめずに返す。11月30日のトナーと同じである。
//   quint verify "立替の払い元_直す前.qnt" --backend=tlc --step=stepWaitOnlyBeforePaying --temporal settles
//     → 違反。30日の決まりが返す前だけだと、返した後に払い元が未定に戻った立替が、片付かない。
module advance_payer_before {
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
  var claim: str         // checking 確かめている、approved 認めた、repaid 返した、refused 返さない、owing 返しすぎ
  var paid: int          // 相良に振り込んだ回数
  var back: int          // 相良から戻った回数
  var shown: bool        // 返しすぎだと示し、相良がこれから振り込みうる
  var paidAfter: str     // 最後に振り込んだ根拠。検査のためだけに持つ

  action init = all {
    judged' = "unclear", turn' = 0, sent' = Set(), known' = "unclear", seen' = 0, claim' = "checking",
    paid' = 0, back' = 0, shown' = false, paidAfter' = "none",
  }
  action keepMatching = all { judged' = judged, turn' = turn, sent' = sent }
  action keepPaid = all { paid' = paid, back' = back, paidAfter' = paidAfter }
  action keepMoney = all { keepPaid, shown' = shown }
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
    else "owing"
  // 新しい答えだけを使う。前の答えが遅れて届くか、同じ答えがもう一度届いても、何も変えない。
  action receive(m: Notice): bool = all {
    sent.contains(m), keepMatching, keepPaid,
    known' = if (m._1 > seen) m._2 else known,
    seen' = if (m._1 > seen) m._1 else seen,
    claim' = if (m._1 > seen) claimFor(m._2, net) else claim,
    shown' = (shown or (if (m._1 > seen) claimFor(m._2, net) else claim) == "owing"),
  }
  // 30日待っても答えが出なければ、相良の申し出の額で認めたことにする。仕事に必要かが決まらない場合も、同じに扱う。
  action thirtyDaysPass = all {
    claim == "checking", claim' = if (net == 1) "repaid" else "approved",
    keepMatching, keepMoney, known' = known, seen' = seen,
  }
  action pay = all {
    claim == "approved", net == 0, paid' = paid + 1, claim' = "repaid", paidAfter' = if (known == "own") "own" else "thirty",
    keepMatching, back' = back, shown' = shown, known' = known, seen' = seen,
  }
  // 相良が振り込む。示した後に答えが変わっていても、行き違いで届きうる。
  action giveBack = all {
    shown, net == 1, back' = back + 1, shown' = false, claim' = claimFor(known, 0),
    keepMatching, paid' = paid, paidAfter' = paidAfter, known' = known, seen' = seen,
  }
  action receiveNew = all {
    sent.exists(m => m._1 > seen),
    nondet m = sent.oneOf()
    all { m._1 > seen, receive(m) }
  }
  action receiveAny = all { sent != Set(), nondet m = sent.oneOf() receive(m) }
  action step = stepClosedOncePaid

  // 案1：返した立替は片付いたとして、後の答えで状態を変えない。
  action receiveClosed = all {
    sent != Set(),
    nondet m = sent.oneOf()
    all {
      keepMatching, keepPaid,
      known' = if (m._1 > seen) m._2 else known,
      seen' = if (m._1 > seen) m._1 else seen,
      claim' = if (m._1 > seen) (if (claim == "repaid") claim else claimFor(m._2, net)) else claim,
      shown' = (shown or (if (m._1 > seen) (if (claim == "repaid") claim else claimFor(m._2, net)) else claim) == "owing"),
    }
  }
  action stepClosedOncePaid = {
    nondet p = PAYERS.oneOf()
    any { judge(p), receiveClosed, thirtyDaysPass, pay, giveBack, same }
  }
  // 案2：届いた順に、最後に届いた答えを使う。
  action receiveInOrderOfArrival = all {
    sent != Set(),
    nondet m = sent.oneOf()
    all {
      keepMatching, keepPaid,
      known' = if (true) m._2 else known,
      seen' = if (m._1 > seen) m._1 else seen,
      claim' = if (true) claimFor(m._2, net) else claim,
      shown' = (shown or (if (true) claimFor(m._2, net) else claim) == "owing"),
    }
  }
  action stepLatestArrival = {
    nondet p = PAYERS.oneOf()
    any { judge(p), receiveInOrderOfArrival, thirtyDaysPass, pay, giveBack, same }
  }
  // 案3：相良のお金だという答えが届くたびに、新しい立替として認める。すでに返したお金を見ない。
  action receiveAsNewClaim = all {
    sent != Set(),
    nondet m = sent.oneOf()
    all {
      keepMatching, keepPaid,
      known' = if (m._1 > seen) m._2 else known,
      seen' = if (m._1 > seen) m._1 else seen,
      claim' = if (m._1 > seen) (if (m._2 == "own") "approved" else claimFor(m._2, net)) else claim,
      shown' = (shown or (if (m._1 > seen) (if (m._2 == "own") "approved" else claimFor(m._2, net)) else claim) == "owing"),
    }
  }
  action payWithoutLooking = all {
    claim == "approved", paid' = paid + 1, claim' = "repaid", paidAfter' = if (known == "own") "own" else "thirty",
    keepMatching, back' = back, shown' = shown, known' = known, seen' = seen,
  }
  action stepNewClaim = {
    nondet p = PAYERS.oneOf()
    any { judge(p), receiveAsNewClaim, thirtyDaysPass, payWithoutLooking, giveBack, same }
  }
  // 案4：一度でも返していれば、返したとする。相良が戻したお金を見ない。
  action receiveOnceRepaid = all {
    sent != Set(),
    nondet m = sent.oneOf()
    all {
      keepMatching, keepPaid,
      known' = if (m._1 > seen) m._2 else known,
      seen' = if (m._1 > seen) m._1 else seen,
      claim' = if (m._1 > seen) (if (m._2 == "own" and paid > 0) "repaid" else claimFor(m._2, net)) else claim,
      shown' = (shown or (if (m._1 > seen) (if (m._2 == "own" and paid > 0) "repaid" else claimFor(m._2, net)) else claim) == "owing"),
    }
  }
  action stepOnceRepaid = {
    nondet p = PAYERS.oneOf()
    any { judge(p), receiveOnceRepaid, thirtyDaysPass, pay, giveBack, same }
  }
  // 案5：明細を確かめず、確かめている間にも返す。
  action payUnchecked = all {
    Set("approved", "checking").contains(claim), net == 0, paid' = paid + 1, claim' = "repaid",
    paidAfter' = if (known == "own") "own" else if (claim == "approved") "thirty" else "unchecked",
    keepMatching, back' = back, shown' = shown, known' = known, seen' = seen,
  }
  action stepPayUnchecked = {
    nondet p = PAYERS.oneOf()
    any { judge(p), receiveAny, thirtyDaysPass, payUnchecked, giveBack, same }
  }
  // 案6：30日待つ決まりを、返す前の立替にだけ当てる。
  action thirtyBeforePaying = all {
    claim == "checking", net == 0, claim' = "approved", keepMatching, keepMoney, known' = known, seen' = seen,
  }
  action stepWaitOnlyBeforePaying = {
    nondet p = PAYERS.oneOf()
    any { judge(p), receiveAny, thirtyBeforePaying, pay, giveBack, same }
  }

  // 安全性：相良の手元に、払い戻しが二度分は残らない。
  val neverPaidTwice = net >= 0 and net <= 1
  // 内訳：申請の状態と、実際に動いたお金が合う。
  val claimMatchesMoney = and {
    Set("repaid", "owing").contains(claim) implies net == 1,
    Set("approved", "refused").contains(claim) implies net == 0,
  }
  // 一致：最後の答えが届いていれば、申請の状態は、その答えに合う。返しすぎは、見えないままにならない。
  val claimMatchesAnswer = seen == turn implies and {
    known == judged,
    judged == "card" implies Set("refused", "owing").contains(claim),
    judged == "own" implies Set("approved", "repaid").contains(claim),
  }
  // 根拠：返すのは、明細を確かめて相良のお金だと答えた後か、30日待った後だけである。
  val paidWithGrounds = paid > 0 implies Set("own", "thirty").contains(paidAfter)

  val settled = seen == turn and Set("repaid", "refused", "owing").contains(claim)
  temporal settles = (weakFair(receiveNew, (known, seen, claim)) and weakFair(thirtyBeforePaying, claim) and weakFair(pay, (paid, claim))) implies eventually(always(settled))
}
