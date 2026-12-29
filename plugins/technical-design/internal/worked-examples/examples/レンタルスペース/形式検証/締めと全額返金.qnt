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
  // 二つの締めの処理が、それぞれ締めようと決めた月。-1 は決めていない。
  var chosen: int -> int
  // 月ごとの明細の数、利用した月の明細に載った手取り、月ごとに引いた額。
  var statements: int -> int
  var paidForSale: int
  var deducted: int -> int

  pure val MONTHS = Set(0, 1, 2)
  pure val WORKERS = Set(1, 2)
  // 利用料 10,000円から手数料 3,000円を引いた額。
  pure val SALE = 7000
  // 次の月と、その次の月の、ほかの売上から手数料を引いた額。
  pure val OTHERS = Map(0 -> 0, 1 -> 4200, 2 -> 9100)
  pure def cutoff(m: int): int = 2 * m + 1
  pure def min(a: int, b: int): int = if (a < b) a else b

  val deductedTotal = MONTHS.fold(0, (sum, m) => sum + deducted.get(m))

  action init = all {
    clock' = 0, receipt' = "none", acceptedAt' = -1, refundRows' = 0, notices' = 0,
    chosen' = Map(1 -> -1, 2 -> -1),
    statements' = Map(0 -> 0, 1 -> 0, 2 -> 0),
    paidForSale' = -1,
    deducted' = Map(0 -> 0, 1 -> 0, 2 -> 0),
  }

  action keepReceipt = all {
    receipt' = receipt, acceptedAt' = acceptedAt, refundRows' = refundRows, notices' = notices,
  }
  action keepClosing = all {
    chosen' = chosen, statements' = statements,
    paidForSale' = paidForSale, deducted' = deducted,
  }

  action tick = all { clock < 5, clock' = clock + 1, keepReceipt, keepClosing }

  // 貸す人の行をロックしてから時刻を読み、確定まで放さない。間に締めが割り込めないので、一つの操作になる。
  // 同じ結果は、もう一度届くことがある。once：もう受け付けていれば、何も変えない。
  // tells：初めて受け付けた時に、知らせの行も残す。tellsAgain：もう一度届いた時にも残す。
  action receiveWith(once: bool, tells: bool, tellsAgain: bool): bool = all {
    clock' = clock, keepClosing,
    if (once and receipt == "done") all {
      receipt' = receipt, acceptedAt' = acceptedAt, refundRows' = refundRows,
      notices' = if (tellsAgain) notices + 1 else notices,
    } else all {
      receipt' = "done", acceptedAt' = clock, refundRows' = refundRows + 1,
      notices' = if (tells) notices + 1 else notices,
    },
  }
  // 締めの処理が動いたかを見ずに、締めの時刻を過ぎていれば知らせる。
  action receive(once: bool): bool = receiveWith(once, clock >= cutoff(0), false)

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
    clock' = clock, keepReceipt,
    statements' = statements, paidForSale' = paidForSale, deducted' = deducted,
  }

  // 選んだ月を締める。useCutoff：締めの時刻より前の受付だけを、その月の売上に使う。
  // once：同じ月の明細がもうあれば、何も残さずに終える。
  // carry：前の月に引ききれなかった額も引く。引くのは、明細に載せた売上の分だけである。
  action close(w: int, useCutoff: bool, once: bool, carry: bool): bool = {
    val m = chosen.get(w)
    all {
      m >= 0,
      clock' = clock, keepReceipt,
      chosen' = chosen.set(w, -1),
      if (once and statements.get(m) > 0) all {
        statements' = statements, paidForSale' = paidForSale, deducted' = deducted,
      } else {
        val seen = receipt == "done" and (not(useCutoff) or acceptedAt < cutoff(m))
        all {
          statements' = statements.set(m, statements.get(m) + 1),
          paidForSale' = if (m == 0) (if (seen) 0 else SALE) else paidForSale,
          deducted' = if (m > 0 and seen and (carry or acceptedAt >= cutoff(m - 1)))
              deducted.set(m, deducted.get(m) + min(OTHERS.get(m), if (paidForSale == -1) 0 else paidForSale - deductedTotal))
            else deducted,
        }
      },
    }
  }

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
  val safe = saleFollowsCutoff and deductionFollowsCutoff and oneStatement and refundOnce and noticeOnce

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
  // 締めの時刻より前に受け付けた結果が、締めた後にもう一度届いても、知らせない。
  run noNoticeTest = init.then(receive(true)).then(tick).then(choose(1, true)).then(close(1, true, true, true)).then(receive(true))
    .expect(refundRows == 1 and notices == 0 and safe)
}
