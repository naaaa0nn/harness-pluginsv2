// 利用不能の合意を一度受け付けたとき、返金額と貸主の売上の両方が、月次締めの前後にかかわらず正しく決まるかを調べる。
// 検証する資料：利用不能の予約の業務連携、返金の業務知識、返金の永続化、貸主への支払いの業務知識、予約の業務知識。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 予約一件と、その貸主の三か月分の支払明細を扱う。利用料は20、手数料を引いた後の売上は14とする。
// 予約を取り消せば半額の10を返し、取消料から手数料を引いた額は7である。ほかの予約の売上は、月ごとに0、7、21のどれかとする。7では控除しきれず、21では控除しきれる。
module unusable_room {
  // 時刻は八つに分ける。
  pure val BEFORE_START = 0     // 利用開始時刻より前
  pure val START = 1            // 利用開始時刻ちょうど
  pure val AFTER_START = 2      // 利用開始時刻より後、1月目の月次締めの時刻より前
  // 3 は1月目、5 は2月目、7 は3月目の月次締めの時刻ちょうど。4 と 6 は、その間の時刻。
  pure val LAST = 7
  pure val MONTHS = Set(1, 2, 3)
  pure def monthOf(t: int): int = if (t <= AFTER_START) 1 else (t - 1) / 2 + 1
  pure def least(a: int, b: int): int = if (a < b) a else b

  type State = {
    now: int,
    cancelled: bool,            // 借主が予約を取り消したか
    receivedAt: int,            // 利用不能の受付時刻。-1 は受付なし
    refund: int,                // 返金額。-1 は、まだ決まっていない
    closed: int,                // 月次締めを終えた最後の対象月
    others: int -> int,         // 対象月ごとの、支払明細に計上したほかの予約の売上
    deducts: int -> int,        // 対象月ごとの、この予約の控除額
    paid: int,                  // 月次締めを終えた支払明細の、支払額の合計
    rest: int,                  // この予約の未控除額
    // ここから下は検査用である。
    decided: int, refusedWrongly: bool, acceptedWrongly: bool,
  }
  var s: State

  def received: bool = s.receivedAt != -1
  // 貸主への支払いの業務知識「売上」：取消済みの予約では、借主に返さなかった取消料だけが売上になる。
  // 貸主への支払いの業務知識「売上」：利用不能の予約では、借主に利用料の全額を返すので、売上は0円になる。
  // 今の予約の状態で、この予約について貸主が受け取るはずの額。
  def due: int = if (received) 0 else if (s.cancelled) 7 else 14
  // 利用不能の予約の業務連携「控除しきれない未控除額は、次の支払明細へ繰り越す」：利用不能の予約で貸主に渡る額のうち、貸主が受け取るはずの額を超える分を過払い額という。
  def overpaid: int = s.paid - MONTHS.fold(0, (sum, m) => sum + s.others.get(m)) - due

  action init = s' = {
    now: BEFORE_START, cancelled: false, receivedAt: -1, refund: -1, closed: 0, others: MONTHS.mapBy(_ => 0), deducts: MONTHS.mapBy(_ => 0), paid: 0, rest: 0,
    decided: 0, refusedWrongly: false, acceptedWrongly: false,
  }
  action advance = all { s.now < LAST, s' = s.with("now", s.now + 1) }
  action stutter = s' = s

  // 利用不能の予約の業務連携「利用不能の受付」：利用不能の受付を確定する時刻が、予約の利用開始時刻より後である
  // 利用不能の予約の業務連携「利用不能の受付」：予約が取消済みではない
  // 利用不能の予約の業務連携「連携する事実と識別方法」：プロダクトは、一件の予約について、利用不能の合意を一度しか受け付けない。
  def acceptOk: bool = s.now > START and not(s.cancelled) and not(received)
  // 利用不能の予約の業務連携「概要」：一つの利用不能の合意から、返金額と売上の両方を決める。
  // 返金の永続化「記録する事実と時点」：利用不能の合意を受け付けることと、返金額を利用料の全額に決めることは、いつも一緒に起きる
  // 利用不能の受付。refunds は返金額も一緒に決めるか、deducts は月次締めの後なら未控除額も一緒に決めるか。
  action receive(accept: bool, refunds: bool, deducts: bool): bool = all { s.decided < 2,
    val t = s.with("refusedWrongly", s.refusedWrongly or (acceptOk and not(accept)))
      .with("acceptedWrongly", s.acceptedWrongly or (accept and not(acceptOk)))
    val r = if (refunds) t.with("refund", 20).with("decided", s.decided + 1) else t
    s' = if (accept) r.with("receivedAt", if (received) s.receivedAt else s.now)
      .with("rest", if (deducts and s.closed >= 1) s.rest + 14 else s.rest) else t }
  // 利用不能の予約の業務連携「月次締めの前後による売上の訂正方法」：対象月の月次締めの時刻である翌月1日0時より前に、プロダクトが利用不能の合意を受け付けた場合は、売上を0円として計上する。
  // 利用不能の予約の業務連携「月次締めの前後による売上の訂正方法」：月次締めの時刻ちょうどかそれより後に受け付けた場合は、利用不能の受付時刻が属する月の支払明細から控除を始める。
  // 利用不能の予約の業務連携「控除しきれない未控除額は、次の支払明細へ繰り越す」：支払明細で控除しきれなかった未控除額は、控除し終えるまで次の支払明細へ繰り越す。
  // 貸主への支払いの業務知識「支払額の計算」：引けるのは、合計が0円になるまでである。
  // 貸主への支払いの業務知識「月次締めが遅れた場合」：後の対象月の月次締めは、前の対象月の月次締めを終えてから行う。
  // 月次締め。reads は、この予約の利用不能の合意を受け付けたと読むか。carries は、未控除額を次の支払明細へ繰り越すか。
  // waits は、利用不能の受付時刻が属する月まで控除を始めないか。
  action close(other: int, reads: bool, carries: bool, waits: bool): bool =
    val m = s.closed + 1
    all { s.now >= 2 * m + 1, m <= 3,
      if (m == 1) {
        // この予約の売上を計上する。月次締めが遅れ、月次締めの時刻から後に受け付けていれば、未控除額が生まれる。
        val net = if (s.cancelled) 7 else if (reads and monthOf(s.receivedAt) <= 1) 0 else 14
        s' = s.with("closed", 1).with("others", s.others.set(1, other)).with("paid", net + other)
          .with("rest", if (reads and net == 14) 14 else 0)
      } else {
        val deduct = if (reads and (not(waits) or monthOf(s.receivedAt) <= m)) least(other, s.rest) else 0
        s' = s.with("closed", m).with("others", s.others.set(m, other)).with("deducts", s.deducts.set(m, deduct)).with("paid", s.paid + other - deduct)
          .with("rest", if (carries or deduct == 0) s.rest - deduct else 0)
      } }
  // 予約の業務知識「予約の取消し」：プロダクトが取消しを確定する時刻が、利用開始時刻より前である
  // 借主が予約を取り消す。
  action cancel = all { s.now < START, not(s.cancelled), s.decided < 2,
    s' = s.with("cancelled", true).with("refund", 10).with("decided", s.decided + 1) }

  action closeNow(other: int): bool = close(other, received, true, true)
  // 今の決まり
  action receiveNow = receive(acceptOk, true, true)
  action step = {
    nondet other = Set(0, 7, 21).oneOf()
    any { advance, cancel, receiveNow, closeNow(other), stutter }
  }

  // 利用不能の予約の業務連携「常に成り立つ条件」：利用不能の予約では、返金額は利用料の全額であり、貸主に渡る額は、未控除額が0円になった時に0円になる。
  val bothFixed = received implies s.refund == 20 and (s.closed >= 1 and s.rest == 0 implies overpaid == 0)
  // 利用不能の予約の業務連携「常に成り立つ条件」：未控除額が残っている間は、過払い額と未控除額が等しい。
  // 未控除額が0円になった後も、過払い額と等しいかを調べる。
  val overpaidIsRest = s.closed >= 1 implies overpaid == s.rest
  // 利用不能の予約の業務連携「月次締めの前後による売上の訂正方法」：月次締めの時刻ちょうどかそれより後に受け付けた場合は、利用不能の受付時刻が属する月の支払明細から控除を始める。
  // 利用不能の予約の業務連携「控除しきれない未控除額は、次の支払明細へ繰り越す」：支払明細で控除しきれなかった未控除額は、控除し終えるまで次の支払明細へ繰り越す。
  // 控除を、月次締めの判定の式も未控除額も使わず、受付時刻、前の月までの控除額、その月の売上から別に求める。
  // どの月の控除額も、その月の売上も、まだ引いていない額も超えず、どちらかに届くまで引いてある。
  val deductedByRule = Set(2, 3).forall(m => m <= s.closed implies {
    val total = if (3 <= s.receivedAt and s.receivedAt < 2 * m + 1) 14 else 0
    val left = total - (if (m == 3) s.deducts.get(2) else 0)
    val deduct = s.deducts.get(m)
    deduct <= s.others.get(m) and deduct <= left and (deduct == s.others.get(m) or deduct == left)
  })
  // 返金の業務知識「常に成り立つ条件」：一件の予約の返金は、多くても一回である。
  // 利用不能の予約の業務連携「連携する事実と識別方法」：プロダクトは、一件の予約について、利用不能の合意を一度しか受け付けない。
  // 返金額が決まる回数を数える。
  val refundOnce = s.decided <= 1
  // 利用不能の予約の業務連携「利用不能の受付」：プロダクトは、次の二つを満たせば、利用不能の合意を受け付ける。
  // 利用不能の予約の業務連携「誤解しやすい点」：利用不能の受付には、利用終了時刻から数える期限が無い。
  val noWrongRefusal = not(s.refusedWrongly)
  // 利用不能の予約の業務連携「利用不能の受付」：プロダクトが受付を断ったとき、予約の状態も、返金額も、貸主の支払明細も変わらない。
  // 条件が一つでも欠ければ受け付けない。
  val noWrongAccept = not(s.acceptedWrongly)

  run beforeCloseTest = init.then(2.reps(_ => advance)).then(receiveNow).then(advance).then(closeNow(0))
    .expect(s.refund == 20 and s.paid == 0 and s.rest == 0)
  run atMidnightTest = init.then(3.reps(_ => advance)).then(receiveNow).then(closeNow(0))
    .expect(s.refund == 20 and s.paid == 14 and s.rest == 14)
  run carryOverTest = init.then(3.reps(_ => advance)).then(closeNow(0)).then(receiveNow).then(2.reps(_ => advance))
    .then(closeNow(7)).expect(s.paid == 14 and s.rest == 7 and overpaid == 7)
    .then(2.reps(_ => advance)).then(closeNow(7)).expect(s.rest == 0 and overpaid == 0)
  // 一つの支払明細で控除しきれて、支払額が残る。
  run deductAtOnceTest = init.then(3.reps(_ => advance)).then(receiveNow).then(closeNow(0)).then(2.reps(_ => advance)).then(closeNow(21))
    .expect(s.refund == 20 and s.deducts.get(2) == 14 and s.others.get(2) - s.deducts.get(2) == 7 and s.rest == 0 and overpaid == 0)
    .then(2.reps(_ => advance)).then(closeNow(21)).expect(s.deducts.get(3) == 0)
  // 3月目に受け付け、遅れて2月目の月次締めをしても、2月分からは控除しない。
  run receiveBeforeLateCloseTest = init.then(3.reps(_ => advance)).then(closeNow(0)).then(3.reps(_ => advance)).then(receiveNow)
    .then(closeNow(7)).expect(s.deducts.get(2) == 0 and s.rest == 14)
    .then(advance).then(closeNow(7)).expect(s.deducts.get(3) == 7 and s.rest == 7 and deductedByRule)
  run neverEarnsTest = init.then(3.reps(_ => advance)).then(closeNow(0)).then(receiveNow).then(4.reps(_ => advance))
    .then(closeNow(0)).then(closeNow(0)).expect(s.refund == 20 and s.rest == 14 and overpaid == 14)
  run usedRoomTest = init.then(3.reps(_ => advance)).then(closeNow(0)).expect(s.paid == 14 and s.refund == -1 and overpaid == 0)
  run atStartTest = init.then(advance).then(receiveNow).expect(not(received) and s.refund == -1)
  run cancelledTest = init.then(cancel).then(2.reps(_ => advance)).then(receiveNow).expect(not(received) and s.refund == 10)
  run twiceTest = init.then(2.reps(_ => advance)).then(receiveNow).then(advance).then(receiveNow)
    .expect(s.decided == 1 and s.receivedAt == AFTER_START)
}
