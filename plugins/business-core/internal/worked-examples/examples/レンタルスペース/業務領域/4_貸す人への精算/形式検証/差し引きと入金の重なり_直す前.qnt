// 引き切れない額の差し引きと、入金がすれ違ったとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「差し引きと入金の重なり.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module deduct_and_pay_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet s = Set(0, 2, -1).oneOf()
    nondet p = 1.to(4).oneOf()
    any { cutoff, pays(p), close(s), stutter }
  }

  val oneSideIsZero = carry >= 0 and lastSent >= 0 and (month > 0 implies carry == 0 or lastSent == 0)
  val nothingTakenTwice = sent + waiting - paidIn - carry == earned - over
  val noPayoutWhileOwing = lastSent > 0 implies carry == 0

  action somePayment = { nondet p = 1.to(4).oneOf() pays(p) }
  action paymentClearsCarry = { nondet p = 1.to(4).oneOf() paysWith(p, carry - p) }
  // 入金を受け取っただけで、支払明細に載せない。
  action stepPaymentNotLoaded = {
    nondet s = Set(0, 2, -1).oneOf()
    any { cutoff, somePayment, closeWith(s, 0), stutter }
  }
  // 入金を受け取った時に繰り越す額も減らし、支払明細にも載せる。
  action stepPaymentCountedTwice = {
    nondet s = Set(0, 2, -1).oneOf()
    any { cutoff, paymentClearsCarry, close(s), stutter }
  }
  // 引き切れない額が残っていても、その月の売上を払う。
  action payFirst(x: int): bool = all {
    cut, cut' = false, month' = month + 1, over' = over, carry' = carry, waiting' = waiting, counted' = 0, earned' = earned + x, sent' = sent + x, lastSent' = x, paidIn' = paidIn,
  }
  action stepPayFirst = {
    nondet s = Set(0, 2, -1).oneOf()
    any { cutoff, somePayment, payFirst(s), stutter }
  }
}
