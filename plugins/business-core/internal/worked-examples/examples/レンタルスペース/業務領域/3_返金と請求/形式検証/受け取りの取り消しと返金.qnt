// 受け取った代金を、カード会社が後から取り消すことと、使えなかった分の返金が重なっても、借りる人に二度返さないか。
// 確かめる決まりと、性質の名前：
//   負担額と売上の業務知識「受け取ったお金が、後から取り消される」    receivedIsTrue
//   負担額と売上の業務知識「返す額、請求する額」                      neverReturnedTwice
//
// 返金の処理は、読む一歩と確定する一歩に分けた。
// 捨てたもの：サービス料、一部だけの取り消し、返金の頼みと答え（減額と返金の重なりで調べる）、貸す人の売上。売上は、受け取れたかどうかから求めない。
//
//   quint verify "受け取りの取り消しと返金.qnt" --backend=tlc --invariants neverReturnedTwice receivedIsTrue
//   quint test "受け取りの取り消しと返金.qnt"
module reversal_and_refund {
  // 受け取った代金は4、サービス料は捨てた。使えなかった分は1で、負担額は4から3になる。
  pure val PAID = 4
  pure val CUT = 1
  type Refund = { reading: bool, amount: int }
  type State = {
    happened: int,      // カード会社の側で起きたことの数。1 は取り消し、2 は異議を認めた、3 はもう一度の取り消し
    heard: int,         // 使っている知らせの番号
    newest: int,        // 聞いた中で、いちばん後の知らせの番号（検査のためだけに持つ）
    cut: bool,          // 使えなかった分が決まった
    refunded: int,      // 返した額
    work: Refund,       // 返金の処理が読んだ、返す額
    twice: bool,        // 確定する時に、受け取れていない額を返した（検査のためだけに持つ）
  }
  var s: State
  pure def larger(a: int, b: int): int = if (a > b) a else b
  pure def reversedAt(n: int): bool = n == 1 or n == 3
  // 返す額。受け取れている額から、負担額と、もう返した額を引く。0より小さければ0。
  pure def due(t: State): int = larger((if (reversedAt(t.heard)) 0 else PAID) - (PAID - (if (t.cut) CUT else 0)) - t.refunded, 0)

  action init = s' = { happened: 0, heard: 0, newest: 0, cut: false, refunded: 0, work: { reading: false, amount: 0 }, twice: false }
  action card = all { s.happened < 3, s' = { ...s, happened: s.happened + 1 } }
  // 知らせは、遅れ、入れ替わり、二度届く。使っている知らせより後のものだけを使う。
  action hear(n: int): bool = all { n <= s.happened, n > s.heard, s' = { ...s, heard: n, newest: larger(s.newest, n) } }
  action decideCut = all { not(s.cut), s' = { ...s, cut: true } }
  action read = all { not(s.work.reading), due(s) > 0, s' = { ...s, work: { reading: true, amount: due(s) } } }
  action commitWith(amount: int): bool = all {
    s.work.reading,
    s' = { ...s, work: { reading: false, amount: 0 }, refunded: s.refunded + amount, twice: s.twice or amount > due(s) },
  }
  action commit = commitWith(due(s))
  action stutter = s' = s
  action stepWith(hearing: int => bool, finish: bool): bool = {
    nondet n = 1.to(3).oneOf()
    any { card, hearing(n), decideCut, read, finish, stutter }
  }
  action step = stepWith(hear, commit)

  // 分かっている取り消しの分を、借りる人にもう一度返さない。
  val neverReturnedTwice = not(s.twice)
  // すべての知らせを聞いたら、受け取れた額として数えているものが、カード会社でいま残っている額と同じである。
  val receivedIsTrue = s.newest == s.happened implies reversedAt(s.heard) == reversedAt(s.happened)

  // 前件に届く例
  // 使えなかった分を返す。
  run refundTest = init.then(decideCut).then(read).then(commit).expect(s.refunded == 1)
  // 返す額を読んだ後に、取り消しの知らせが届く。確定する時に読み直し、返さない。
  run reversedWhileRefundingTest = init.then(decideCut).then(read).then(card).then(hear(1)).then(commit).expect(s.refunded == 0)
  // 異議が認められれば、使えなかった分を返す。
  run restoredTest = init.then(card).then(hear(1)).then(decideCut).then(read).fail()
  run restoredThenRefundTest = init.then(card).then(hear(1)).then(decideCut).then(card).then(hear(2)).then(read).then(commit).expect(s.refunded == 1)
  // 異議を認めた知らせが、取り消しの知らせより先に届く。古い知らせは使わない。
  run swappedTest = init.then(card).then(card).then(hear(2)).then(hear(1)).fail()
}
