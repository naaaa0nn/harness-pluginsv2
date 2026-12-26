// 引き切れない額の、支払いからの差し引きと、請求への入金がすれ違っても、同じ額を二度受け取らないか（直す前）。
// 状態、数、捨てたもの、性質と決まりの対応は「差し引きと請求の重なり.qnt」と同じである。請求の扱いだけが違う二つの案を並べる。
//
//   quint run "差し引きと請求の重なり_直す前.qnt" --step=stepPaymentOnlyClearsBill --invariant=nothingTakenTwice --max-steps=30
//     → 違反。入金を請求の消し込みにだけ使うと、同じ額を支払いからも引く（BDD-HOST-PAYOUT-011）。
//   quint run "差し引きと請求の重なり_直す前.qnt" --step=stepBillLeavesCarry --invariant=noPayoutWhileOwing --max-steps=30
//     → 違反。請求した額を繰り越しから外すと、返していない人に、売上を満額で振り込む（「貸す人に請求する額」）。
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

  action start(d: int): bool = all {
    over' = d, carry' = d, month' = 0, count' = 0, bill' = 0, billOpen' = false, waiting' = 0, counted' = 0, cut' = false,
    earned' = 0, sent' = 0, paidIn' = 0, lastSent' = 0,
  }
  action init = { nondet d = Set(1, 3).oneOf() start(d) }
  action keepMoney = all { month' = month, over' = over, carry' = carry, count' = count, bill' = bill, earned' = earned, sent' = sent, lastSent' = lastSent }

  action cutoff = all {
    not(cut), month < MONTHS, cut' = true, counted' = waiting, waiting' = waiting, billOpen' = billOpen, paidIn' = paidIn, keepMoney,
  }
  action hostPays = all {
    billOpen, bill > 0, billOpen' = false, waiting' = waiting + bill, paidIn' = paidIn + bill, cut' = cut, counted' = counted, keepMoney,
  }
  // s は、この月に載せる売上の支払い。loadPayment が偽なら、入金を行に載せない。keepInCarry が偽なら、請求した額を繰り越しから外す。
  action close(s: int, loadPayment: bool, keepInCarry: bool): bool = {
    val net = s + (if (loadPayment) counted else 0) - carry
    val out = if (net >= 0) net else 0
    val rest = if (net < 0) 0 - net else 0
    val n = if (rest > 0) count + 1 else 0
    val asked = if (n >= 3) rest else 0
    all {
      cut, cut' = false, month' = month + 1, over' = over, count' = if (keepInCarry) n else if (asked > 0) 0 else n,
      carry' = if (keepInCarry) rest else rest - asked,
      bill' = if (keepInCarry or asked > 0) asked else bill, billOpen' = if (keepInCarry or asked > 0) asked > 0 else billOpen,
      waiting' = waiting - counted, counted' = 0, earned' = earned + s, sent' = sent + out, lastSent' = out, paidIn' = paidIn,
    }
  }
  action stutter = all { cut' = cut, counted' = counted, waiting' = waiting, billOpen' = billOpen, paidIn' = paidIn, keepMoney }
  action steps(loadPayment: bool, keepInCarry: bool): bool = {
    nondet s = Set(0, 2).oneOf()
    any { cutoff, hostPays, close(s, loadPayment, keepInCarry), stutter }
  }
  action step = stepPaymentOnlyClearsBill
  // 案1：請求しても繰り越しは残すが、入金は請求を消すだけで、行に載せない。
  action stepPaymentOnlyClearsBill = steps(false, true)
  // 案2：請求した額を繰り越しから外し、別に取り立てる。
  action stepBillLeavesCarry = steps(true, false)

  val oneSideIsZero = carry >= 0 and lastSent >= 0 and (month > 0 implies carry == 0 or lastSent == 0)
  val nothingTakenTwice = sent + waiting - paidIn - carry == earned - over
  val noPayoutWhileOwing = lastSent > 0 implies carry == 0 and not(billOpen and bill > 0)
}
