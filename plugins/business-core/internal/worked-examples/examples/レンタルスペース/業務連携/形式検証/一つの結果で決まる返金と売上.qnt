// 利用不能の合意を一度受け付けたとき、返金額と貸主の売上の両方が、月次締めの前後にかかわらず正しく決まるかを調べる。
// 検証する資料：利用不能の予約の抽象モデル。注釈の I、A、O、P は、その資料の記号である。
// 予約一件と、その貸主の三か月分の支払明細を扱う。利用料は20、手数料を引いた後の売上は14とする。
// 予約を取り消せば半額の10を返し、取消料から手数料を引いた額は7である。ほかの予約の売上は、月ごとに0か7とする。
module unusable_room {
  // 時刻は八つに分ける。
  pure val BEFORE_START = 0     // 利用開始時刻より前
  pure val START = 1            // 利用開始時刻ちょうど
  pure val AFTER_START = 2      // 利用開始時刻より後、1月目の月次締めの時刻より前
  // 3 は1月目、5 は2月目、7 は3月目の月次締めの時刻ちょうど。4 と 6 は、その間の時刻。
  pure val LAST = 7
  pure def monthOf(t: int): int = if (t <= AFTER_START) 1 else (t - 1) / 2 + 1
  pure def least(a: int, b: int): int = if (a < b) a else b

  type State = {
    now: int,
    cancelled: bool,            // 借主が予約を取り消したか
    receivedAt: int,            // 利用不能の受付時刻。-1 は受付なし
    refund: int,                // 返金額。-1 は、まだ決まっていない
    closed: int,                // 月次締めを終えた最後の対象月
    others: int,                // 支払明細に計上した、ほかの予約の売上の合計
    paid: int,                  // 月次締めを終えた支払明細の、支払額の合計
    rest: int,                  // この予約の未控除額
    // ここから下は検査用である。
    decided: int, refusedWrongly: bool, acceptedWrongly: bool,
  }
  var s: State

  def received: bool = s.receivedAt != -1
  // 今の予約の状態で、この予約について貸主が受け取るはずの額。
  def due: int = if (received) 0 else if (s.cancelled) 7 else 14
  // 過払い額。
  def overpaid: int = s.paid - s.others - due

  action init = s' = {
    now: BEFORE_START, cancelled: false, receivedAt: -1, refund: -1, closed: 0, others: 0, paid: 0, rest: 0,
    decided: 0, refusedWrongly: false, acceptedWrongly: false,
  }
  action advance = all { s.now < LAST, s' = s.with("now", s.now + 1) }
  action stutter = s' = s

  // O1 利用不能の合意を受け付ける。refunds は返金額も一緒に決めるか、deducts は月次締めの後なら未控除額も一緒に決めるか（P2）。
  def acceptOk: bool = s.now > START and not(s.cancelled) and not(received)       // O1 ①②③
  action receive(accept: bool, refunds: bool, deducts: bool): bool = all { s.decided < 2,
    val t = s.with("refusedWrongly", s.refusedWrongly or (acceptOk and not(accept)))
      .with("acceptedWrongly", s.acceptedWrongly or (accept and not(acceptOk)))
    val r = if (refunds) t.with("refund", 20).with("decided", s.decided + 1) else t
    s' = if (accept) r.with("receivedAt", if (received) s.receivedAt else s.now)
      .with("rest", if (deducts and s.closed >= 1) s.rest + 14 else s.rest) else t }
  // O2 月次締めを行う。reads は、この予約の利用不能の合意を受け付けたと読むか。carries は、未控除額を次の支払明細へ繰り越すか。
  action close(other: int, reads: bool, carries: bool): bool =
    val m = s.closed + 1
    all { s.now >= 2 * m + 1, m <= 3,
      if (m == 1) {
        // この予約の売上を計上する。月次締めが遅れ、月次締めの時刻から後に受け付けていれば、未控除額が生まれる。
        val net = if (s.cancelled) 7 else if (reads and monthOf(s.receivedAt) <= 1) 0 else 14
        s' = s.with("closed", 1).with("others", other).with("paid", net + other)
          .with("rest", if (reads and net == 14) 14 else 0)
      } else {
        val deduct = if (reads and monthOf(s.receivedAt) <= m) least(other, s.rest) else 0
        s' = s.with("closed", m).with("others", s.others + other).with("paid", s.paid + other - deduct)
          .with("rest", if (carries or deduct == 0) s.rest - deduct else 0)
      } }
  // O3 借主が予約を取り消す。
  action cancel = all { s.now < START, not(s.cancelled), s.decided < 2,
    s' = s.with("cancelled", true).with("refund", 10).with("decided", s.decided + 1) }

  action closeNow(other: int): bool = close(other, received, true)
  // 今の決まり
  action receiveNow = receive(acceptOk, true, true)
  action step = {
    nondet other = Set(0, 7).oneOf()
    any { advance, cancel, receiveNow, closeNow(other), stutter }
  }

  // I1 利用不能の予約では、返金額は利用料の全額で、未控除額が0円なら、貸主に渡る額は0円である。
  val bothFixed = received implies s.refund == 20 and (s.closed >= 1 and s.rest == 0 implies overpaid == 0)
  // I2 未控除額がある間も無くなった後も、過払い額と未控除額は等しい。
  val overpaidIsRest = s.closed >= 1 implies overpaid == s.rest
  // I3 返金額が決まるのは、多くても一回である。
  val refundOnce = s.decided <= 1
  // A1 事前条件がそろえば、利用不能の受付を断らない。
  val noWrongRefusal = not(s.refusedWrongly)
  // A2 事前条件が欠ければ、利用不能の合意を受け付けない。
  val noWrongAccept = not(s.acceptedWrongly)

  run beforeCloseTest = init.then(2.reps(_ => advance)).then(receiveNow).then(advance).then(closeNow(0))
    .expect(s.refund == 20 and s.paid == 0 and s.rest == 0)
  run atMidnightTest = init.then(3.reps(_ => advance)).then(receiveNow).then(closeNow(0))
    .expect(s.refund == 20 and s.paid == 14 and s.rest == 14)
  run carryOverTest = init.then(3.reps(_ => advance)).then(closeNow(0)).then(receiveNow).then(2.reps(_ => advance))
    .then(closeNow(7)).expect(s.paid == 14 and s.rest == 7 and overpaid == 7)
    .then(2.reps(_ => advance)).then(closeNow(7)).expect(s.rest == 0 and overpaid == 0)
  run neverEarnsTest = init.then(3.reps(_ => advance)).then(closeNow(0)).then(receiveNow).then(4.reps(_ => advance))
    .then(closeNow(0)).then(closeNow(0)).expect(s.refund == 20 and s.rest == 14 and overpaid == 14)
  run usedRoomTest = init.then(3.reps(_ => advance)).then(closeNow(0)).expect(s.paid == 14 and s.refund == -1 and overpaid == 0)
  run atStartTest = init.then(advance).then(receiveNow).expect(not(received) and s.refund == -1)
  run cancelledTest = init.then(cancel).then(2.reps(_ => advance)).then(receiveNow).expect(not(received) and s.refund == 10)
  run twiceTest = init.then(2.reps(_ => advance)).then(receiveNow).then(advance).then(receiveNow)
    .expect(s.decided == 1 and s.receivedAt == AFTER_START)
}
