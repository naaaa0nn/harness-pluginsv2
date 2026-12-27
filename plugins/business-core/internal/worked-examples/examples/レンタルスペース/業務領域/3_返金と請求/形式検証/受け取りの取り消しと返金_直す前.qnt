// 受け取りの取り消しと返金が重なったとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「受け取りの取り消しと返金.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module reversal_and_refund_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = stepWith(hear, commit)
  // 返す額を、読んだ時のまま確定する。
  action stepAsRead = stepWith(hear, commitWith(s.work.amount))
  // カード会社から戻った額を見ずに、返す額を求める。
  pure def dueBlind(t: State): int = larger((if (t.cut) CUT else 0) - t.refunded, 0)
  action stepBlind = {
    nondet n = 1.to(3).oneOf()
    any {
      card, hear(n), decideCut, stutter, commitWith(dueBlind(s)),
      all { not(s.work.reading), dueBlind(s) > 0, s' = { ...s, work: { reading: true, amount: dueBlind(s) } } },
    }
  }
  // 知らせを、届いた順に使う。
  action stepArrivalOrder = stepWith(n => all { n <= s.happened, s' = { ...s, heard: n, newest: larger(s.newest, n) } }, commit)

  // 分かっている取り消しの分を、借りる人にもう一度返さない。
  val neverReturnedTwice = not(s.twice)
  // すべての知らせを聞いたら、受け取れた額として数えているものが、カード会社でいま残っている額と同じである。
  val receivedIsTrue = s.newest == s.happened implies reversedAt(s.heard) == reversedAt(s.happened)
}
