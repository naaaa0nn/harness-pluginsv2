// 引き切れない額の、支払いからの差し引きと、貸す人からの入金がすれ違っても、同じ額を二度受け取らないか。
// 確かめる決まりと、性質の名前：
//   貸す人への精算の業務知識 状態不変条件3「振り込む額か、次へ繰り越す額の、少なくとも一方は0円である」  oneSideIsZero、nothingTakenTwice
//   貸す人への精算の業務知識「振り込む額と、次の月へ繰り越す額」                                      noPayoutWhileOwing
//   貸す人への精算の業務知識 BDD-HOST-PAYOUT-011、BDD-HOST-PAYOUT-012                                  nothingTakenTwice
//
//   nothingTakenTwice   振り込んだ額 + まだ行に載せていない入金 − 入金の合計 − 繰り越す額 = 載せた売上 − はじめに払いすぎた額
//   noPayoutWhileOwing  返していない額が残る人には、振り込まない
//
// 締める日の0時に数える入金を決め、その後で締める。0時から締めるまでの入金は、次の月に数える。
// 捨てたもの：仲介手数料、日付、振込の成否、払ってもらう頼み方。貸す人は一人で、はじめに1か3を払いすぎている。月ごとの支払いは0か2である。取り消された居残りの料金を引く月は-1になる。月は6つである。
// 貸す人は、支払明細にある繰り越す額の全部か一部を、いつでも払える。載せていない入金がある間は、次を払わない。範囲を小さくするためである。
//
//   quint verify "差し引きと入金の重なり.qnt" --backend=tlc --invariants oneSideIsZero nothingTakenTwice noPayoutWhileOwing
//   quint test "差し引きと入金の重なり.qnt"
module deduct_and_pay {
  pure val MONTHS: int = 6
  var month: int            // 締め終えた月の数
  var over: int             // はじめに払いすぎた額
  var carry: int            // 次の月へ繰り越す額
  var waiting: int          // 受け取ったが、まだ行に載せていない入金
  var counted: int          // そのうち、締める日の0時より前に受け取ったもの
  var cut: bool             // 締める日の0時を過ぎ、まだ締めていない
  var earned: int           // 載せた売上の支払いの合計
  var sent: int             // 振り込んだ額の合計
  var paidIn: int           // 入金の合計
  var lastSent: int         // 最後の支払明細の、振り込む額

  action start(d: int): bool = all {
    over' = d, carry' = d, month' = 0, waiting' = 0, counted' = 0, cut' = false, earned' = 0, sent' = 0, paidIn' = 0, lastSent' = 0,
  }
  action init = { nondet d = Set(1, 3).oneOf() start(d) }
  action keepMoney = all { month' = month, over' = over, earned' = earned, sent' = sent, lastSent' = lastSent }

  action cutoff = all {
    not(cut), month < MONTHS, cut' = true, counted' = waiting, waiting' = waiting, paidIn' = paidIn, carry' = carry, keepMoney,
  }
  action pays(p: int): bool = paysWith(p, carry)
  action paysWith(p: int, newCarry: int): bool = all {
    waiting == 0, p > 0, p <= carry, waiting' = p, paidIn' = paidIn + p, carry' = newCarry, cut' = cut, counted' = counted, keepMoney,
  }
  // s は、この月に載せる売上の支払い。loaded は、行に載せる入金。
  action closeWith(s: int, loaded: int): bool = {
    val net = s + loaded - carry
    val out = if (net >= 0) net else 0
    all {
      cut, cut' = false, month' = month + 1, over' = over, carry' = if (net < 0) 0 - net else 0,
      waiting' = waiting - counted, counted' = 0, earned' = earned + s, sent' = sent + out, lastSent' = out, paidIn' = paidIn,
    }
  }
  action close(s: int): bool = closeWith(s, counted)
  action stutter = all { cut' = cut, counted' = counted, waiting' = waiting, paidIn' = paidIn, carry' = carry, keepMoney }
  action step = {
    nondet s = Set(0, 2, -1).oneOf()
    nondet p = 1.to(4).oneOf()
    any { cutoff, pays(p), close(s), stutter }
  }

  val oneSideIsZero = carry >= 0 and lastSent >= 0 and (month > 0 implies carry == 0 or lastSent == 0)
  val nothingTakenTwice = sent + waiting - paidIn - carry == earned - over
  val noPayoutWhileOwing = lastSent > 0 implies carry == 0

  // 前件に届く例
  action monthOf(s: int): bool = cutoff.then(close(s))
  // 次の売上から引き切る（BDD-HOST-PAYOUT-008）。
  run deductedTest = start(1).then(monthOf(0)).expect(carry == 1).then(monthOf(2)).expect(lastSent == 1 and carry == 0)
  // 一部だけを引き、残りを繰り越す（BDD-HOST-PAYOUT-009）。
  run partlyDeductedTest = start(3).then(monthOf(0)).then(monthOf(2)).expect(lastSent == 0 and carry == 1)
  // 払われたら、支払いからは引かない（BDD-HOST-PAYOUT-011）。
  run paidTest = start(1).then(monthOf(0)).then(pays(1)).then(monthOf(2)).expect(lastSent == 2 and carry == 0)
  // 締める日の0時の後に払う。先に引いてしまい、次の月に返す（BDD-HOST-PAYOUT-012）。
  run crossedTest =
    start(1).then(monthOf(0)).then(cutoff).then(pays(1)).then(close(2)).expect(lastSent == 1 and waiting == 1)
      .then(monthOf(0)).expect(lastSent == 1 and sent == 2 and waiting == 0)
}
