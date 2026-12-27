// 中止の返金と、主催者の誤りの償いが、どちらの順で決まっても、同じ人が受け取る合計が同じになるか（直す前）。
// 状態、数、捨てたもの、性質と決まりの対応は「返金と償いの順序.qnt」と同じである。引き方だけが違う三つの案を並べる。
//
//   quint verify "返金と償いの順序_直す前.qnt" --backend=tlc --step=stepRefundIgnoresFault --invariants sameTotal
//     → 違反。返金が、先に払った償いを引かないと、最初の値段より多く払う。
//   quint verify "返金と償いの順序_直す前.qnt" --backend=tlc --step=stepAsRead --invariants sameTotal
//     → 違反。先に払った額を読んだまま確定すると、どちらも引かずに払う（BDD-TICKET-ISSUING-036）。
//   quint verify "返金と償いの順序_直す前.qnt" --backend=tlc --step=stepIgnoresPerson --invariants othersUntouched
//     → 違反。券だけを見て引くと、別の人に払った分が、代金を払った人か持ち主の受け取る額から引かれる。
module repayment_order_before {
  pure val PRICE: int = 3                       // 最初に売れた時の値段
  pure val KINDS: Set[str] = Set("refund", "fault")   // 中止の返金、主催者の誤りの償い
  type Work = { busy: bool, before: int }       // before は、同じ人に先に払った額として読んだ値

  var paid: int                  // 代金を払った人が払った額。リセールでは最初の値段より安いことがある
  var same: bool                 // 代金を払った人と、いまの持ち主が同じ
  var amounts: str -> int        // 決まった額。-1 は、まだ決まっていない
  var works: str -> Work         // 読んで、まだ確定していない処理

  pure def other(k: str): str = if (k == "refund") "fault" else "refund"
  // もう一方の処理で、すでに払った額。相手が別の人なら引かない。
  def already(k: str): int = if (same and amounts.get(other(k)) > 0) amounts.get(other(k)) else 0
  pure def base(k: str, p: int): int = if (k == "refund") p else PRICE
  pure def floor(n: int): int = if (n < 0) 0 else n

  action init = { nondet p = 0.to(PRICE).oneOf() nondet s = Set(true, false).oneOf() initWith(p, s) }
  action initWith(p: int, s: bool): bool = all {
    paid' = p, same' = s, amounts' = KINDS.mapBy(_ => -1), works' = KINDS.mapBy(_ => { busy: false, before: 0 }),
  }
  action read(k: str): bool = all {
    not(works.get(k).busy), amounts.get(k) == -1, works' = works.set(k, { busy: true, before: already(k) }), paid' = paid, same' = same, amounts' = amounts,
  }
  action commitAs(k: str, minus: int): bool = all {
    works.get(k).busy, works' = works.set(k, { busy: false, before: 0 }), amounts' = amounts.set(k, floor(base(k, paid) - minus)), paid' = paid, same' = same,
  }
  action plan(minus: str -> int): bool = { nondet k = KINDS.oneOf() any { read(k), commitAs(k, minus.get(k)) } }
  action step = stepRefundIgnoresFault
  // 案1：返金は、先に払った償いを引かない。
  action stepRefundIgnoresFault = plan(Map("refund" -> 0, "fault" -> already("fault")))
  // 案2：先に払った額を、読んだままにする。
  action stepAsRead = plan(KINDS.mapBy(k => works.get(k).before))
  // 案3：相手が同じ人かを見ない。
  action stepIgnoresPerson = plan(KINDS.mapBy(k => floor(amounts.get(other(k)))))

  val bothDecided = KINDS.forall(k => amounts.get(k) >= 0)
  val sameTotal = same and bothDecided implies amounts.get("refund") + amounts.get("fault") == PRICE
  val othersUntouched = not(same) implies (amounts.get("refund") >= 0 implies amounts.get("refund") == paid) and (amounts.get("fault") >= 0 implies amounts.get("fault") == PRICE)
}
