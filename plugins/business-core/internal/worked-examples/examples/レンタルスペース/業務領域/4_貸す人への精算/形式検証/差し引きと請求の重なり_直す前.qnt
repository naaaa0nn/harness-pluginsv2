// 引き切れない額の差し引きと、請求への入金がすれ違ったとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「差し引きと請求の重なり.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module deduct_and_bill_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = steps(true, true)

  val oneSideIsZero = carry >= 0 and lastSent >= 0 and (month > 0 implies carry == 0 or lastSent == 0)
  val nothingTakenTwice = sent + waiting - paidIn - carry == earned - over
  val noPayoutWhileOwing = lastSent > 0 implies carry == 0 and not(billOpen and bill > 0)
  // 請求するのは、三回続けて返し切れなかった時であり、その時だけである。
  val billedAfterThree = (bill > 0) == (owing >= 3) and (bill > 0 implies bill == carry)

  // 入金を、請求を消すためだけに使い、支払明細に載せない。
  action stepPaymentOnlyClearsBill = steps(false, true)
  // 請求した額を、繰り越す額から外す。
  action stepBillLeavesCarry = steps(true, false)
  // 一度でも引き切れなければ、すぐに請求する。
  action stepBillAtOnce = {
    nondet s = Set(0, 2, -1).oneOf()
    any { cutoff, hostPays, closeWith(s, true, true, 1, rest => count + 1), stutter }
  }
  // 一部を引けたら、回数を数え直す。
  action stepPartResets = {
    nondet s = Set(0, 2, -1).oneOf()
    any { cutoff, hostPays, closeWith(s, true, true, 3, rest => if (s > 0) 1 else count + 1), stutter }
  }
  // 引き切れない額が残っていても、その月の売上を払う。
  action payFirst(s: int): bool = all {
    cut, cut' = false, month' = month + 1, over' = over, carry' = carry, count' = count, bill' = bill, billOpen' = billOpen, owing' = owing,
    waiting' = waiting, counted' = 0, earned' = earned + s, sent' = sent + s, lastSent' = s, paidIn' = paidIn,
  }
  action stepPayFirst = {
    nondet s = Set(0, 2, -1).oneOf()
    any { cutoff, hostPays, payFirst(s), stutter }
  }
}
