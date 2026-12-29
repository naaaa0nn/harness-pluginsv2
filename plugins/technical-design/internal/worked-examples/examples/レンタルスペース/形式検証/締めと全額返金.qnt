// 一件の予約の売上を、三か月の締めと、使えなかったという結果の受付で追う。金額は円。
//
// 時刻 clock：0 は利用した月、1 はその月を締める時刻ちょうど、2 は次の月、
//             3 は次の月を締める時刻ちょうど、4 はその次の月、5 はそれを締める時刻ちょうど。
// 月 0、1、2 の締めの時刻は 1、3、5 である。
// 締めは、締めの時刻に動くとは限らない。遅れても、動かないまま次の月になってもよい。
module CloseAndRefund {
  // 受付の状態。none：受付なし。doing：時刻を読んだが、まだ確定していない（条件を外したモデルだけが使う）。done：確定した。
  var clock: int
  var receipt: str
  var acceptedAt: int
  var refundRows: int
  var notices: int               // 売上の訂正を貸す人に知らせる行の数
  var refund: int                // 返金の行に残した、返す額。-1 は、まだ決まっていない
  var answerWrong: bool          // 検査用。結果の受付への答えを誤ったか
  var endsAt: int                // 予約の利用時間が終わる時刻。0 か、締めの時刻ちょうどの 1。途中で変わらない
  // 二つの締めの処理が、それぞれ締めようと決めた月。-1 は決めていない。
  var chosen: int -> int
  // 月ごとの明細の数、利用した月の明細に載った手取り、月ごとに引いた額。
  var statements: int -> int
  var paidForSale: int
  var deducted: int -> int

  pure val MONTHS = Set(0, 1, 2)
  pure val WORKERS = Set(1, 2)
  pure val FEE = 10000
  // 利用料 10,000円から手数料 3,000円を引いた額。
  pure val SALE = 7000
  // 次の月と、その次の月の、ほかの売上から手数料を引いた額。
  pure val OTHERS = Map(0 -> 0, 1 -> 4200, 2 -> 9100)
  pure def cutoff(m: int): int = 2 * m + 1
  pure def min(a: int, b: int): int = if (a < b) a else b

  val deductedTotal = MONTHS.fold(0, (sum, m) => sum + deducted.get(m))

  action initEndingAt(end: int): bool = all {
    endsAt' = end, refund' = -1, answerWrong' = false,
    clock' = 0, receipt' = "none", acceptedAt' = -1, refundRows' = 0, notices' = 0,
    chosen' = Map(1 -> -1, 2 -> -1),
    statements' = Map(0 -> 0, 1 -> 0, 2 -> 0),
    paidForSale' = -1,
    deducted' = Map(0 -> 0, 1 -> 0, 2 -> 0),
  }

  action init = { nondet end = Set(0, 1).oneOf() initEndingAt(end) }

  action keepReceipt = all {
    refund' = refund, answerWrong' = answerWrong,
    receipt' = receipt, acceptedAt' = acceptedAt, refundRows' = refundRows, notices' = notices,
  }
  action keepClosing = all {
    chosen' = chosen, statements' = statements, endsAt' = endsAt,
    paidForSale' = paidForSale, deducted' = deducted,
  }

  action tick = all { clock < 5, clock' = clock + 1, keepReceipt, keepClosing }

  // 貸す人の行をロックしてから時刻を読み、確定まで放さない。間に締めが割り込めないので、一つの操作になる。
  // 同じ結果は、もう一度届くことがある。once：もう受け付けていれば、何も変えない。
  // tells：初めて受け付けた時に、知らせの行も残す。tellsAgain：もう一度届いた時にも残す。
  // amount：返す額。answer：運営への答え。accepted か、already（もう受け付けている）。
  action receiveWith(once: bool, tells: bool, tellsAgain: bool, amount: int, answer: str): bool = all {
    clock' = clock, keepClosing,
    answerWrong' = (answerWrong or answer != (if (refundRows > 0) "already" else "accepted")),
    if (once and receipt == "done") all {
      receipt' = receipt, acceptedAt' = acceptedAt, refundRows' = refundRows, refund' = refund,
      notices' = if (tellsAgain) notices + 1 else notices,
    } else all {
      receipt' = "done", acceptedAt' = clock, refundRows' = refundRows + 1, refund' = amount,
      notices' = if (tells) notices + 1 else notices,
    },
  }
  // 締めの処理が動いたかを見ずに、締めの時刻を過ぎていれば知らせる。
  def receiveAnswer: str = if (receipt == "done") "already" else "accepted"
  action receive(once: bool): bool = receiveWith(once, clock >= cutoff(0), false, FEE, receiveAnswer)

  // 締めの処理は、締めの時刻を過ぎた月のうち、まだ締めていない一番古い月を選ぶ。
  // inOrder：前の月を締め終えるまで、後の月を選ばない。
  action choose(w: int, inOrder: bool): bool = all {
    chosen.get(w) == -1,
    nondet m = MONTHS.oneOf()
    all {
      clock >= cutoff(m), statements.get(m) == 0,
      inOrder implies MONTHS.filter(x => x < m).forall(x => statements.get(x) > 0),
      chosen' = chosen.set(w, m),
    },
    clock' = clock, keepReceipt, endsAt' = endsAt,
    statements' = statements, paidForSale' = paidForSale, deducted' = deducted,
  }

  // 選んだ月を締める。useCutoff：締めの時刻より前の受付だけを、その月の売上に使う。
  // once：同じ月の明細がもうあれば、何も残さずに終える。
  // carry：前の月に引ききれなかった額も引く。引くのは、明細に載せた売上の分だけである。
  // atCutoff：利用時間が締めの時刻ちょうどに終わった予約を、締める月に入れる。
  action closeWith(w: int, useCutoff: bool, once: bool, carry: bool, atCutoff: bool): bool = {
    val m = chosen.get(w)
    all {
      m >= 0,
      clock' = clock, keepReceipt, endsAt' = endsAt,
      chosen' = chosen.set(w, -1),
      if (once and statements.get(m) > 0) all {
        statements' = statements, paidForSale' = paidForSale, deducted' = deducted,
      } else {
        val end = if (atCutoff) endsAt - 1 else endsAt
        // 利用時間が終わった時刻が、前の締めの時刻より後で、この締めの時刻以前か。
        val ended = end < cutoff(m) and (m == 0 or end >= cutoff(m - 1))
        val seen = receipt == "done" and (not(useCutoff) or acceptedAt < cutoff(m))
        all {
          statements' = statements.set(m, statements.get(m) + 1),
          paidForSale' = if (ended) (if (seen) 0 else SALE) else paidForSale,
          deducted' = if (m > 0 and seen and (carry or acceptedAt >= cutoff(m - 1)))
              deducted.set(m, deducted.get(m) + min(OTHERS.get(m), if (paidForSale == -1) 0 else paidForSale - deductedTotal))
            else deducted,
        }
      },
    }
  }

  action close(w: int, useCutoff: bool, once: bool, carry: bool): bool = closeWith(w, useCutoff, once, carry, true)

  action idle = all { clock' = clock, keepReceipt, keepClosing }

  action step = any {
    tick, receive(true), idle,
    choose(1, true), choose(2, true), close(1, true, true, true), close(2, true, true, true),
  }

  // 締めた明細の売上は、締めの時刻より前に受け付けたかどうかだけで決まる。
  val saleFollowsCutoff = paidForSale == -1 or
    paidForSale == (if (receipt == "done" and acceptedAt < cutoff(0)) 0 else SALE)
  // どの月に引く額も、受け付けた時刻と、前の月までに引いた額と、その月の手取りだけで決まる。締めの式は使わずに書く。
  // 引いた額は、手取りも、まだ引いていない額も超えず、どちらかに届いている。
  val deductionFollowsCutoff = Set(1, 2).forall(m => statements.get(m) > 0 implies {
    val total = if (receipt == "done" and acceptedAt >= cutoff(0) and acceptedAt < cutoff(m)) SALE else 0
    val left = total - (if (m == 2) deducted.get(1) else 0)
    val amount = deducted.get(m)
    amount <= OTHERS.get(m) and amount <= left and (amount == OTHERS.get(m) or amount == left)
  })
  val oneStatement = MONTHS.forall(m => statements.get(m) <= 1)
  val refundOnce = refundRows == (if (receipt == "done") 1 else 0)
  // 締めの時刻から後に受け付けた結果だけを、一度だけ知らせる。
  val noticeOnce = notices == (if (receipt == "done" and acceptedAt >= cutoff(0)) 1 else 0)
  // 返す額は、いつ受け付けても利用料の全額である。
  val fullRefund = refund == (if (receipt == "done") 10000 else -1)
  // 初めての結果には受け付けたと答え、もう一度届いた結果には、もう受け付けていると答える。
  val rightAnswer = not(answerWrong)
  // 利用した月の明細に、その予約の売上が載っている。0円の売上も含む。
  val saleInMonth = statements.get(0) > 0 implies paidForSale != -1
  val safe = and {
    saleFollowsCutoff, deductionFollowsCutoff, oneStatement, refundOnce, noticeOnce, fullRefund, rightAnswer, saleInMonth,
  }

  run usedTest = init.then(tick).then(choose(1, true)).then(close(1, true, true, true))
    .expect(paidForSale == 7000 and safe)
  run beforeCutoffTest = init.then(receive(true)).then(tick).then(choose(1, true)).then(close(1, true, true, true))
    .expect(paidForSale == 0 and refundRows == 1 and safe)
  // 締めが遅れ、その間に締めの時刻ちょうどの受付が入る。
  run lateCloseTest = init.then(tick).then(receive(true)).then(tick).then(choose(1, true)).then(close(1, true, true, true))
    .expect(acceptedAt == 1 and paidForSale == 7000 and safe)
  // 二か月分の締めが動かず、後からまとめて動いた。古い月から締め、引ききれない額を繰り越す。
  run missedMonthsTest = init.then(tick).then(receive(true)).then(4.reps(_ => tick))
    .then(choose(1, true)).then(close(1, true, true, true))
    .then(choose(1, true)).then(close(1, true, true, true))
    .then(choose(1, true)).then(close(1, true, true, true))
    .expect(paidForSale == 7000 and deducted == Map(0 -> 0, 1 -> 4200, 2 -> 2800) and safe)
  // 同じ月の締めが二つ重なった。
  run closeTwiceTest = init.then(tick).then(choose(1, true)).then(choose(2, true))
    .then(close(1, true, true, true)).then(close(2, true, true, true))
    .expect(statements.get(0) == 1 and safe)
  // 締めた後に、同じ結果がもう一度届いた。
  run receiveTwiceTest = init.then(tick).then(receive(true)).then(choose(1, true)).then(close(1, true, true, true))
    .then(tick).then(receive(true)).expect(refundRows == 1 and acceptedAt == 1 and notices == 1 and safe)
  // 締めの時刻より前に受け付けても、後に受け付けても、10,000円を返す。もう一度届いたら、もう受け付けていると答える。
  run refundTest = init.then(receive(true)).expect(refund == 10000 and receiveAnswer == "already").then(tick).then(receive(true))
    .expect(refund == 10000 and refundRows == 1 and safe)
  run lateRefundTest = init.then(3.reps(_ => tick)).expect(receiveAnswer == "accepted").then(receive(true))
    .expect(refund == 10000 and receiveAnswer == "already" and safe)
  // 利用時間が0時ちょうどに終わった予約を、前の月の明細に入れる。
  run endsAtMidnightTest = initEndingAt(1).then(tick).then(choose(1, true)).then(close(1, true, true, true))
    .expect(statements.get(0) == 1 and paidForSale == 7000 and safe)
  // 締めの時刻より前に受け付けた結果が、締めた後にもう一度届いても、知らせない。
  run noNoticeTest = init.then(receive(true)).then(tick).then(choose(1, true)).then(close(1, true, true, true)).then(receive(true))
    .expect(refundRows == 1 and notices == 0 and safe)
}
