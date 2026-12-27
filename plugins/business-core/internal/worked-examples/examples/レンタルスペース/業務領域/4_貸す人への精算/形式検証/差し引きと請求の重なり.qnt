// 引き切れない額の、支払いからの差し引きと、請求への入金がすれ違っても、同じ額を二度受け取らないか。
// 確かめる決まりと、性質の名前：
//   貸す人への精算の業務知識 状態不変条件3「振り込む額か、次へ繰り越す額の、少なくとも一方は0円である」  oneSideIsZero、nothingTakenTwice
//   貸す人への精算の業務知識「貸す人に請求する額」                                                    noPayoutWhileOwing、billedAfterThree
//   貸す人への精算の業務知識 BDD-HOST-PAYOUT-011、BDD-HOST-PAYOUT-012                                  nothingTakenTwice
//
//   nothingTakenTwice   振り込んだ額 + まだ行に載せていない入金 − 入金の合計 − 繰り越す額 = 載せた売上 − はじめに払いすぎた額
//   noPayoutWhileOwing  返していない額が残る人には、振り込まない
//
// 締める日の0時に数える入金を決め、その後で締める。0時から締めるまでの入金は、次の月に数える。
// 捨てたもの：仲介手数料、日付、振込の成否。貸す人は一人で、はじめに1か3を払いすぎている。月ごとの支払いは0か2である。取り消された居残りの料金を引く月は-1になる。月は6つである。
// 請求された人は、請求の額を、いつでも一度払える。
//
//   quint verify "差し引きと請求の重なり.qnt" --backend=tlc --invariants oneSideIsZero nothingTakenTwice noPayoutWhileOwing billedAfterThree
//   quint test "差し引きと請求の重なり.qnt"
module deduct_and_bill {
  pure val MONTHS: int = 6
  var month: int            // 締め終えた月の数
  var over: int             // はじめに払いすぎた額
  var carry: int            // 次の月へ繰り越す額
  var count: int            // 引き切れなかった回数
  var bill: int             // いま請求している額
  var billOpen: bool        // その請求を、まだ払っていない
  var waiting: int          // 受け取ったが、まだ行に載せていない入金
  var counted: int          // そのうち、締める日の0時より前に受け取ったもの
  var cut: bool             // 締める日の0時を過ぎ、まだ締めていない
  var earned: int           // 載せた売上の支払いの合計
  var sent: int             // 振り込んだ額の合計
  var paidIn: int           // 入金の合計
  var lastSent: int         // 最後の支払明細の、振り込む額
  var owing: int            // 続けて返し切れていない月の数（検査のためだけに持つ）

  action start(d: int): bool = all {
    over' = d, carry' = d, month' = 0, count' = 0, bill' = 0, billOpen' = false, waiting' = 0, counted' = 0, cut' = false,
    earned' = 0, sent' = 0, paidIn' = 0, lastSent' = 0, owing' = 0,
  }
  action init = { nondet d = Set(1, 3).oneOf() start(d) }
  action keepMoney = all { month' = month, over' = over, carry' = carry, count' = count, bill' = bill, earned' = earned, sent' = sent, lastSent' = lastSent, owing' = owing }

  action cutoff = all {
    not(cut), month < MONTHS, cut' = true, counted' = waiting, waiting' = waiting, billOpen' = billOpen, paidIn' = paidIn, keepMoney,
  }
  action hostPays = all {
    billOpen, bill > 0, billOpen' = false, waiting' = waiting + bill, paidIn' = paidIn + bill, cut' = cut, counted' = counted, keepMoney,
  }
  action close(s: int, loadPayment: bool, keepInCarry: bool): bool = closeWith(s, loadPayment, keepInCarry, 3, rest => count + 1)
  // askAt は、請求を始める回数。counts は、残りがある時の、新しい回数。
  // s は、この月に載せる売上の支払い。loadPayment が偽なら、入金を行に載せない。keepInCarry が偽なら、請求した額を繰り越しから外す。
  action closeWith(s: int, loadPayment: bool, keepInCarry: bool, askAt: int, counts: int => int): bool = {
    val net = s + (if (loadPayment) counted else 0) - carry
    val out = if (net >= 0) net else 0
    val rest = if (net < 0) 0 - net else 0
    val n = if (rest > 0) counts(rest) else 0
    val asked = if (n >= askAt) rest else 0
    all {
      cut, cut' = false, month' = month + 1, owing' = if (rest > 0) owing + 1 else 0, over' = over, count' = if (keepInCarry) n else if (asked > 0) 0 else n,
      carry' = if (keepInCarry) rest else rest - asked,
      bill' = if (keepInCarry or asked > 0) asked else bill, billOpen' = if (keepInCarry or asked > 0) asked > 0 else billOpen,
      waiting' = waiting - counted, counted' = 0, earned' = earned + s, sent' = sent + out, lastSent' = out, paidIn' = paidIn,
    }
  }
  action stutter = all { cut' = cut, counted' = counted, waiting' = waiting, billOpen' = billOpen, paidIn' = paidIn, keepMoney }
  action steps(loadPayment: bool, keepInCarry: bool): bool = {
    nondet s = Set(0, 2, -1).oneOf()
    any { cutoff, hostPays, close(s, loadPayment, keepInCarry), stutter }
  }
  action step = steps(true, true)

  val oneSideIsZero = carry >= 0 and lastSent >= 0 and (month > 0 implies carry == 0 or lastSent == 0)
  val nothingTakenTwice = sent + waiting - paidIn - carry == earned - over
  val noPayoutWhileOwing = lastSent > 0 implies carry == 0 and not(billOpen and bill > 0)
  // 請求するのは、三回続けて返し切れなかった時であり、その時だけである。
  val billedAfterThree = (bill > 0) == (owing >= 3) and (bill > 0 implies bill == carry)

  // 前件に届く例
  action monthOf(s: int): bool = cutoff.then(close(s, true, true))
  // 次の売上から引き切る（BDD-HOST-PAYOUT-008）。
  run deductedTest = start(1).then(monthOf(0)).expect(carry == 1 and count == 1).then(monthOf(2)).expect(lastSent == 1 and carry == 0 and count == 0)
  // 一部だけ引き、回数は増える（BDD-HOST-PAYOUT-009）。
  run partlyDeductedTest = start(3).then(monthOf(0)).then(monthOf(2)).expect(lastSent == 0 and carry == 1 and count == 2 and bill == 0)
  // 三回で請求し、払われたら、支払いからは引かない（BDD-HOST-PAYOUT-010、BDD-HOST-PAYOUT-011）。
  run billedAndPaidTest =
    start(1).then(monthOf(0)).then(monthOf(0)).then(monthOf(0)).expect(bill == 1 and carry == 1)
      .then(hostPays).then(monthOf(2)).expect(lastSent == 2 and carry == 0)
  // 締める日の0時の後に払う。先に引いてしまい、次の月に返す（BDD-HOST-PAYOUT-012）。
  run crossedTest =
    start(1).then(monthOf(0)).then(monthOf(0)).then(monthOf(0)).then(cutoff).then(hostPays).then(close(2, true, true)).expect(lastSent == 1 and waiting == 1)
      .then(monthOf(0)).expect(lastSent == 1 and sent == 2 and waiting == 0)
}
