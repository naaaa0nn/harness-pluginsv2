// 使えなかった結果を一度受け付けたとき、返金と売上の両方が、締めの前後にかかわらず直るかを調べる。
// 検証する資料：部屋を使えなかった予約の業務連携の「片方だけが直ったままにしない」。
// 利用時間が終わった予約一件を扱う。額は、返金も売上も、一件分を1とする。
module unusable_room {
  // 時刻は四つに分ける。
  pure val BEFORE_CLOSE = 1     // 利用した月を締める時刻の直前
  pure val MIDNIGHT = 2         // 利用した月を締める時刻ちょうど
  pure val AFTER = 3         // その後、次の月の間
  pure val NEXT_CLOSE = 4       // 次の月を締める時刻

  var now: int
  var receivedAt: int           // 結果の受付時刻。0 は受付なし
  var receipts: int             // 受け付けた回数
  var refunds: int              // 全額を返すと決めた回数
  var usedMonthSale: int             // 利用した月の分の明細の売上。-1 は締める前
  var corrected: int            // 次の月の分の明細で引いた額。-1 は締める前

  action init = all { now' = BEFORE_CLOSE, receivedAt' = 0, receipts' = 0, refunds' = 0, usedMonthSale' = -1, corrected' = -1 }
  action keepReceipt = all { receivedAt' = receivedAt, receipts' = receipts }
  action keepPayout = all { usedMonthSale' = usedMonthSale, corrected' = corrected }

  action advance = all { now < NEXT_CLOSE, now' = now + 1, keepReceipt, keepPayout, refunds' = refunds }
  // 運営が結果を受け付ける。limit は、受け付ける回数の上限である。
  action receive(limit: int): bool = all {
    now < NEXT_CLOSE, receipts < limit, receipts' = receipts + 1,
    receivedAt' = if (receipts == 0) now else receivedAt, now' = now, keepPayout, refunds' = refunds,
  }
  // 返金は、受付を受けて全額を返すと決める。売上とは別の時に決まる。
  action decideRefund = all {
    refunds < receipts, refunds' = refunds + 1, now' = now, keepReceipt, keepPayout,
  }
  // 利用した月の分を締める。reflected は、結果をこの締めに入れるかである。
  action closeUsedMonth(reflected: bool): bool = all {
    now >= MIDNIGHT, usedMonthSale == -1, usedMonthSale' = if (reflected) 0 else 1,
    corrected' = corrected, now' = now, keepReceipt, refunds' = refunds,
  }
  // 次の月の分を締める。reflected は、結果をこの明細で引くかである。
  action closeNextMonth(reflected: bool): bool = all {
    now == NEXT_CLOSE, usedMonthSale != -1, corrected == -1, corrected' = if (reflected) receipts else 0,
    usedMonthSale' = usedMonthSale, now' = now, keepReceipt, refunds' = refunds,
  }
  action stutter = all { now' = now, keepReceipt, keepPayout, refunds' = refunds }

  val inUsedMonth = receivedAt > 0 and receivedAt < MIDNIGHT
  val inNextMonth = receivedAt >= MIDNIGHT
  action step = any { advance, receive(1), decideRefund, closeUsedMonth(inUsedMonth), closeNextMonth(inNextMonth), stutter }

  // 返金は一度だけ決まる。
  val refundOnce = refunds <= 1
  // 次の月の分まで締めたら、使えなかった予約の売上はちょうど0になり、ほかの予約の売上は残る。
  val salesMatchResult = corrected != -1 implies usedMonthSale - corrected == (if (receivedAt > 0) 0 else 1)

  run beforeCloseTest = init.then(receive(1)).then(advance).then(closeUsedMonth(inUsedMonth)).then(decideRefund)
    .expect(usedMonthSale == 0 and refunds == 1).then(2.reps(_ => advance)).then(closeNextMonth(inNextMonth)).expect(corrected == 0)
  run atMidnightTest = init.then(advance).then(receive(1)).then(closeUsedMonth(inUsedMonth)).expect(usedMonthSale == 1)
    .then(decideRefund).then(2.reps(_ => advance)).then(closeNextMonth(inNextMonth)).expect(corrected == 1 and refunds == 1)
  run usedRoomTest = init.then(advance).then(closeUsedMonth(inUsedMonth)).then(2.reps(_ => advance))
    .then(closeNextMonth(inNextMonth)).expect(usedMonthSale == 1 and corrected == 0 and refunds == 0)
}
