// 返金と償いの順序.qnt の引き方を、一つずつ変える。どの step でどの性質が落ちるかは、検証の記録.md にある。
// 状態、数、性質の意味は、返金と償いの順序.qnt と同じである。
module repayment_order_before {
  pure val PRICE: int = 3                       // 最初に売れた時の値段
  pure val KINDS: Set[str] = Set("refund", "fault")   // 中止の返金、主催者の誤りの償い
  pure val UNDECIDED: int = -9
  type Work = { busy: bool, before: int }       // before は、同じ人に先に払った額として読んだ値

  var paid: int                  // 代金を払った人が払った額。リセールでは最初の値段より安いことがある
  var same: bool                 // 代金を払った人と、いまの持ち主が同じ
  var amounts: str -> int        // 決まった額。UNDECIDED は、まだ決まっていない
  var works: str -> Work         // 読んで、まだ確定していない処理

  pure def other(k: str): str = if (k == "refund") "fault" else "refund"
  // もう一方の処理で、すでに払った額。相手が別の人なら引かない。
  def already(k: str): int = if (same and amounts.get(other(k)) > 0) amounts.get(other(k)) else 0
  pure def base(k: str, p: int): int = if (k == "refund") p else PRICE
  pure def floor(n: int): int = if (n < 0) 0 else n

  action init = { nondet p = 0.to(PRICE).oneOf() nondet s = Set(true, false).oneOf() initWith(p, s) }
  action initWith(p: int, s: bool): bool = all {
    paid' = p, same' = s, amounts' = KINDS.mapBy(_ => UNDECIDED), works' = KINDS.mapBy(_ => { busy: false, before: 0 }),
  }
  action read(k: str): bool = all {
    not(works.get(k).busy), amounts.get(k) == UNDECIDED, works' = works.set(k, { busy: true, before: already(k) }), paid' = paid, same' = same, amounts' = amounts,
  }
  action commitAs(k: str, minus: int, least: int): bool = {
    val n = base(k, paid) - minus
    all { works.get(k).busy, works' = works.set(k, { busy: false, before: 0 }), amounts' = amounts.set(k, if (n < least) least else n), paid' = paid, same' = same }
  }
  action plan(minus: str -> int, least: int): bool = { nondet k = KINDS.oneOf() any { read(k), commitAs(k, minus.get(k), least) } }
  action step = stepAsAgreed
  action stepAsAgreed = plan(KINDS.mapBy(k => already(k)), 0)                                  // 決まりを変えない。どの性質も通る
  action stepRefundIgnoresFault = plan(Map("refund" -> 0, "fault" -> already("fault")), 0)     // 返金が、先に払った償いを引かない
  action stepFaultIgnoresRefund = plan(Map("refund" -> already("refund"), "fault" -> 0), 0)    // 償いが、先に返した代金を引かない
  action stepAsRead = plan(KINDS.mapBy(k => works.get(k).before), 0)                           // 先に払った額を、読んだままにする
  action stepIgnoresPerson = plan(KINDS.mapBy(k => floor(amounts.get(other(k)))), 0)           // 相手が同じ人かを見ない
  action stepBelowZero = plan(KINDS.mapBy(k => already(k)), -3)                                // 0円を下回った分を、返してもらう

  val bothDecided = KINDS.forall(k => amounts.get(k) != UNDECIDED)
  val sameTotal = same and bothDecided implies amounts.get("refund") + amounts.get("fault") == PRICE
  // 先に払った償いを、取り戻さない。
  val neverTakesBack = KINDS.forall(k => amounts.get(k) != UNDECIDED implies amounts.get(k) >= 0)
  val othersUntouched = not(same) implies (amounts.get("refund") != UNDECIDED implies amounts.get("refund") == paid) and (amounts.get("fault") != UNDECIDED implies amounts.get("fault") == PRICE)
}
