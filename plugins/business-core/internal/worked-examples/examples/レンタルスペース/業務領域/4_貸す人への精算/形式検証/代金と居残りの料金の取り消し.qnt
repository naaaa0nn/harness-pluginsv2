// 借りる人の支払いを、カード会社が後から取り消したとき、利用料では貸す人の支払いが減らず、居残りの料金では一度だけ引き、借りる人に二度返さず、取り消された分が放置されないか。
// 確かめる決まりと、性質の名前：
//   負担額と売上の業務知識「受け取った代金と料金が、後から取り消される」     feeStays、answerIsTrue、toldFirst
//   貸す人への精算の業務知識「この締めの行の売上」                          loadedAsAnswered
//   負担額と売上の業務知識「返す額、請求する額」                            neverReturnedTwice
//   負担額と売上の業務知識「取り消された分を、人が一件ずつ決める」           neverAbandoned
//
// 一つの予約に、支払いが二つある。初めの支払いは利用料2である。後の支払いは、居残りの料金1と、返しすぎた利用料の払い直し1を合わせた2である。
// 後の支払いは、1か2だけが取り消される。残った額は、先に居残りの料金に充てる。
// 利用料の支払いは、取り消された後に異議が認められることがある。知らせは、遅れ、入れ替わり、二度届く。
// 使えなかった分1の返金が、取り消しの前か後に決まることがある。
// 貸す人が取り消しに関わっていたかと、借りる人にどう払ってもらうかは、人が決める。いつ、なぜそう決めるかは写していない。
// 捨てたもの：サービス料、仲介手数料、繰り越し、分けて引くこと（「渡した弁償の取り消し.qnt」で調べた）。
//
//   quint verify "代金と居残りの料金の取り消し.qnt" --backend=tlc --invariants feeStays loadedAsAnswered answerIsTrue toldFirst neverReturnedTwice neverAbandoned
//   quint test "代金と居残りの料金の取り消し.qnt"
module reversed_fee {
  pure val FEE = 2
  pure val OVER = 1
  pure val MONTHS = 3
  type State = {
    feeEvents: int,       // カード会社の側で、利用料の支払いに起きたことの数。1 は取り消し、2 は異議を認めた
    feeHeard: int,        // 使っている知らせの番号
    second: int,          // カード会社の側で、後の支払いから取り消された額
    secondHeard: int,
    told: bool,           // 居残りの料金が減ることを、貸す人に知らせた
    open: bool,           // 取り消された分をどうするかを、人が決めるのを待っている
    settled: bool,        // 人が決めた
    involved: bool,       // 貸す人が関わっていたと、早瀬が決めた
    cut: bool,            // 使えなかった分1が決まった
    refunded: int,        // 返した額
    twice: bool,          // 受け取っていない額を返した（検査のためだけに持つ）
    untold: bool,         // 知らせる前に減らした（検査のためだけに持つ）
    answers: List[int], arrived: Set[int], lists: List[int], rows: List[int], full: bool,
  }
  var s: State
  pure def total(xs: List[int]): int = xs.foldl(0, (a, x) => a + x)
  pure def smaller(a: int, b: int): int = if (a < b) a else b
  pure def larger(a: int, b: int): int = if (a > b) a else b
  // 使えなかった分は、前の人の居残りのせいとし、貸す人の売上は減らない。
  pure def sales(t: State, secondLost: int): int = (if (t.involved) 0 else FEE) + smaller(OVER, 2 - secondLost)
  pure def lostTold(t: State): int = if (t.told) t.secondHeard else 0
  pure def answered(t: State): State = {
    val now = sales(t, lostTold(t))
    if (now == t.answers[t.answers.length() - 1]) t else { ...t, answers: t.answers.append(now) }
  }
  pure def feeLost(t: State): int = if (t.feeHeard == 1) FEE else 0
  // 受け取れている額から、負うべき額と返した額を引いた残り。正なら返し、負なら、人が決めるまで求めない。
  pure def gap(t: State): int = FEE + 2 - feeLost(t) - t.secondHeard - t.refunded - (FEE + 1 + OVER - (if (t.cut) 1 else 0))

  action init = s' = {
    feeEvents: 0, feeHeard: 0, second: 0, secondHeard: 0, told: false, open: false, settled: false, involved: false, cut: false, refunded: 0,
    twice: false, untold: false, answers: List(FEE + OVER), arrived: Set(1), lists: List(), rows: List(), full: false,
  }
  action cardFee = all { s.feeEvents < 2, s' = { ...s, feeEvents: s.feeEvents + 1 } }
  action cardSecond(n: int): bool = all { s.second == 0, s' = { ...s, second: n } }
  // 知らせを受けたら、同じ時に、人が決めるのを待つ一件にする。異議が認められれば、待つものは無くなる。
  action hearFee(n: int): bool = all { n <= s.feeEvents, n > s.feeHeard, s' = { ...s, feeHeard: n, open: n == 1 or (s.open and s.secondHeard > 0) } }
  action hearSecond = all { s.second > 0, s.secondHeard == 0, s' = { ...s, secondHeard: s.second, open: true, settled: false } }
  action tell = all { s.secondHeard > 0, not(s.told), s' = answered({ ...s, told: true }) }
  // 窓口係が、借りる人にどう払ってもらうかを決める。
  action settle = all { s.open, s' = { ...s, open: false, settled: true } }
  // 早瀬が、貸す人が関わっていたと決める。
  action involve = all { s.feeHeard == 1, not(s.involved), s' = answered({ ...s, involved: true }) }
  action decideCut = all { not(s.cut), s' = { ...s, cut: true } }
  action refund = refundWith(gap(s))
  action refundWith(n: int): bool = all { n > 0, s' = { ...s, refunded: s.refunded + n, twice: s.twice or n > larger(gap(s), 0) } }
  action arrive(n: int): bool = all { n <= s.answers.length(), s' = { ...s, arrived: s.arrived.union(Set(n)) } }
  action cutoff = all { s.lists.length() < MONTHS, s.lists.length() == s.rows.length(), s' = { ...s, lists: s.lists.append(s.answers.length()) } }
  def due(t: State): int = t.answers[t.lists[t.rows.length()] - 1] - total(t.rows)
  action closeWith(row: State => int): bool = all {
    s.lists.length() > s.rows.length(), s.arrived.contains(s.lists[s.rows.length()]),
    val x = row(s)
    s' = { ...s, rows: s.rows.append(x), full: true, untold: s.untold or (x < 0 and not(s.told) and not(s.involved)) },
  }
  action close = closeWith(t => due(t))
  action skip = all { s.lists.length() > s.rows.length(), not(s.arrived.contains(s.lists[s.rows.length()])), s' = { ...s, rows: s.rows.append(0), full: false } }
  action stutter = s' = s
  action step = {
    nondet n = 1.to(5).oneOf()
    any { cardFee, cardSecond(smaller(n, 2)), hearFee(n), hearSecond, tell, settle, involve, decideCut, refund, arrive(n), cutoff, close, skip, stutter }
  }

  // 早瀬が、貸す人が関わっていたと決めない限り、渡した額は利用料を下回らない。二度引かないことも含む。
  val feeStays = s.rows.length() > 0 and s.full and not(s.involved) implies total(s.rows) >= FEE and total(s.rows) <= FEE + OVER
  val loadedAsAnswered = s.full implies total(s.rows) == s.answers[s.lists[s.rows.length() - 1] - 1]
  // 最後の答えは、利用料と、残った支払いから先に充てた居残りの料金の合計である。
  val answerIsTrue = s.answers[s.answers.length() - 1] == (if (s.involved) 0 else FEE) + (if (lostTold(s) == 2) 0 else OVER)
  val toldFirst = not(s.untold)
  val neverReturnedTwice = not(s.twice)
  // 取り消されて足りない分は、人が決めるのを待っているか、もう決めてある。
  val neverAbandoned = feeLost(s) + s.secondHeard > 0 implies s.open or s.settled

  // 前件に届く例
  action pay = cutoff.then(close)
  // 渡した後に、利用料の支払いが取り消される。貸す人からは引かない。
  run feeReversedTest = init.then(pay).then(cardFee).then(hearFee(1)).expect(s.open).then(pay).expect(s.rows == List(3, 0)).then(settle).expect(not(s.open))
  // 居残りの料金まで取り消される。知らせてから、次の締めで一度だけ引く。
  run overReversedTest = init.then(pay).then(cardSecond(2)).then(hearSecond).then(tell).then(arrive(2)).then(pay).then(pay).expect(s.rows == List(3, -1, 0))
  // 一部だけ取り消される。残りを居残りの料金に充てるので、引かない。
  run partlyReversedTest = init.then(pay).then(cardSecond(1)).then(hearSecond).then(tell).then(pay).expect(s.rows == List(3, 0) and s.open)
  // 取り消された後に、使えなかった分が決まる。受け取っていないので返さない。
  run cutAfterReversalTest = init.then(cardFee).then(hearFee(1)).then(decideCut).then(refund).fail()
  run cutBeforeReversalTest = init.then(decideCut).then(refund).expect(s.refunded == 1).then(cardFee).then(hearFee(1)).expect(s.open)
  // 異議が認められれば、人が決めるものは無くなる。
  run restoredTest = init.then(cardFee).then(cardFee).then(hearFee(1)).then(hearFee(2)).expect(not(s.open) and s.answers.length() == 1)
  // 異議を認めた知らせが先に届く。古い取り消しの知らせは使わない。
  run swappedTest = init.then(cardFee).then(cardFee).then(hearFee(2)).then(hearFee(1)).fail()
  // 早瀬が、貸す人も関わっていたと決める。次の締めで、利用料を引く。
  run involvedTest = init.then(pay).then(cardFee).then(hearFee(1)).then(involve).then(arrive(2)).then(pay).expect(s.rows == List(3, -2))
}
