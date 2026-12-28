// 一件の予約の売上を、三か月の締めと、使えなかったという結果の受付で追う。金額は円。
//
// 時刻 clock：0 は利用した月、1 はその月を締める時刻ちょうど、2 は次の月、
//             3 は次の月を締める時刻ちょうど、4 はその次の月、5 はそれを締める時刻ちょうど。
// 月 0、1、2 の締めの時刻は 1、3、5 である。
// 締めは、締めの時刻に動くとは限らない。遅れても、動かないまま次の月になってもよい。
// 設計の条件を一つずつ外したモデル。どれも、壊れる順序が見つかるはずである。
module CloseAndRefund {
  // 受付の状態。none：受付なし。doing：時刻を読んだが、まだ確定していない。done：確定した。
  var clock: int
  var receipt: str
  var acceptedAt: int
  var refundRows: int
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
    clock' = 0, receipt' = "none", acceptedAt' = -1, refundRows' = 0,
    chosen' = Map(1 -> -1, 2 -> -1),
    statements' = Map(0 -> 0, 1 -> 0, 2 -> 0),
    paidForSale' = -1,
    deducted' = Map(0 -> 0, 1 -> 0, 2 -> 0),
  }

  action keepReceipt = all {
    receipt' = receipt, acceptedAt' = acceptedAt, refundRows' = refundRows,
  }
  action keepClosing = all {
    chosen' = chosen, statements' = statements,
    paidForSale' = paidForSale, deducted' = deducted,
  }

  action tick = all { clock < 5, clock' = clock + 1, keepReceipt, keepClosing }

  // 貸す人の行をロックしてから時刻を読み、確定まで放さない。間に締めが割り込めないので、一つの操作になる。
  action receive = all {
    receipt == "none",
    clock' = clock, receipt' = "done", acceptedAt' = clock,
    refundRows' = refundRows + 1,
    keepClosing,
  }

  // ロックの前に時刻を読む受付。読んだ時刻と、確定した時刻がずれる。
  action readClockFirst = all {
    receipt == "none",
    clock' = clock, receipt' = "doing", acceptedAt' = clock, refundRows' = refundRows,
    keepClosing,
  }
  action commitLater = all {
    receipt == "doing",
    clock' = clock, receipt' = "done", acceptedAt' = acceptedAt,
    refundRows' = refundRows + 1,
    keepClosing,
  }

  // 締めの処理は、締めの時刻を過ぎた月のうち、まだ締めていない一番古い月を選ぶ。
  action choose(w: int): bool = all {
    chosen.get(w) == -1,
    nondet m = MONTHS.oneOf()
    all {
      clock >= cutoff(m), statements.get(m) == 0,
      MONTHS.filter(x => x < m).forall(x => statements.get(x) > 0),
      chosen' = chosen.set(w, m),
    },
    clock' = clock, keepReceipt,
    statements' = statements, paidForSale' = paidForSale, deducted' = deducted,
  }

  // 選んだ月を締める。useCutoff：締めの時刻より前の受付だけを、その月の売上に使う。
  // once：同じ月の明細がもうあれば、何も残さずに終える。
  action close(w: int, useCutoff: bool, once: bool): bool = {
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
          deducted' = if (m > 0 and seen)
              deducted.set(m, deducted.get(m) + min(OTHERS.get(m), paidForSale - deductedTotal))
            else deducted,
        }
      },
    }
  }

  action idle = all { clock' = clock, keepReceipt, keepClosing }

  // 条件を一つずつ外した進み方。
  action stepLatestState = any {
    tick, receive, idle,
    choose(1), choose(2), close(1, false, true), close(2, false, true),
  }
  action stepClockBeforeLock = any {
    tick, readClockFirst, commitLater, idle,
    choose(1), choose(2), close(1, true, true), close(2, true, true),
  }
  action stepCloseAgain = any {
    tick, receive, idle,
    choose(1), choose(2), close(1, true, false), close(2, true, false),
  }

  // 締めた明細の売上は、締めの時刻より前に受け付けたかどうかだけで決まる。
  val saleFollowsCutoff = paidForSale == -1 or
    paidForSale == (if (receipt == "done" and acceptedAt < cutoff(0)) 0 else SALE)
  // 次の月に引く額は、その月の締めの時刻より前に受け付けたかどうかだけで決まる。
  val deductionFollowsCutoff = statements.get(1) == 0 or
    deducted.get(1) == (if (receipt == "done" and acceptedAt < cutoff(1)) min(OTHERS.get(1), paidForSale) else 0)
  val neverOverDeducted = deductedTotal <= (if (paidForSale == -1) 0 else paidForSale)
  val oneStatement = MONTHS.forall(m => statements.get(m) <= 1)
  val refundOnce = refundRows == (if (receipt == "done") 1 else 0)
  val safe = saleFollowsCutoff and deductionFollowsCutoff and neverOverDeducted and oneStatement and refundOnce

  run usedTest = init.then(tick).then(choose(1)).then(close(1, true, true))
    .expect(paidForSale == 7000 and safe)
  run beforeCutoffTest = init.then(receive).then(tick).then(choose(1)).then(close(1, true, true))
    .expect(paidForSale == 0 and refundRows == 1 and safe)
  // 締めが遅れ、その間に締めの時刻ちょうどの受付が入る。
  run lateCloseTest = init.then(tick).then(receive).then(tick).then(choose(1)).then(close(1, true, true))
    .expect(acceptedAt == 1 and paidForSale == 7000 and safe)
  // 二か月分の締めが動かず、後からまとめて動いた。古い月から締め、引ききれない額を繰り越す。
  run missedMonthsTest = init.then(tick).then(receive).then(4.reps(_ => tick))
    .then(choose(1)).then(close(1, true, true))
    .then(choose(1)).then(close(1, true, true))
    .then(choose(1)).then(close(1, true, true))
    .expect(paidForSale == 7000 and deducted == Map(0 -> 0, 1 -> 4200, 2 -> 2800) and safe)
  // 同じ月の締めが二つ重なった。
  run closeTwiceTest = init.then(tick).then(choose(1)).then(choose(2))
    .then(close(1, true, true)).then(close(2, true, true))
    .expect(statements.get(0) == 1 and safe)
}
