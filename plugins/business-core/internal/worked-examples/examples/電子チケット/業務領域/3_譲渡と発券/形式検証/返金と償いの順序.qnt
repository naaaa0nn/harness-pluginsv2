// 中止の返金と、主催者の誤りの償いが、どちらの順で決まっても、同じ人が受け取る合計が同じになるか（直した後）。
// 確かめる決まりと、性質の名前：
//   中止になった時に返す額、主催者の誤りで果たせなかった時に払う額（業務知識）、BDD-TICKET-ISSUING-036   sameTotal
//   返金と償いの相手が別の人なら、互いに引かない（業務知識）                                         othersUntouched
//
// どちらの処理も、先に払った額を読む一歩と、確定する一歩に分けた。間に、もう一方が確定できる。
// 捨てたもの：取り上げの返金、中止を決めること、使われたか。券は一枚、最初の値段は3、払った額は0から3までのすべてである。
//
//   quint verify "返金と償いの順序.qnt" --backend=tlc --invariants sameTotal othersUntouched → 違反なし
//   quint test "返金と償いの順序.qnt" → 前件に届く例
module repayment_order {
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
  action commitAs(k: str, minus: int): bool = all {
    works.get(k).busy, works' = works.set(k, { busy: false, before: 0 }), amounts' = amounts.set(k, floor(base(k, paid) - minus)), paid' = paid, same' = same,
  }
  // 確定の時点で、同じ人に先に払った額を読み直して引く。
  action commit(k: str): bool = commitAs(k, already(k))
  action stutter = all { paid' = paid, same' = same, amounts' = amounts, works' = works }
  action step = { nondet k = KINDS.oneOf() any { read(k), commit(k), stutter } }

  val bothDecided = KINDS.forall(k => amounts.get(k) != UNDECIDED)
  val sameTotal = same and bothDecided implies amounts.get("refund") + amounts.get("fault") == PRICE
  // 先に払った償いを、取り戻さない。
  val neverTakesBack = KINDS.forall(k => amounts.get(k) != UNDECIDED implies amounts.get(k) >= 0)
  val othersUntouched = not(same) implies (amounts.get("refund") != UNDECIDED implies amounts.get("refund") == paid) and (amounts.get("fault") != UNDECIDED implies amounts.get("fault") == PRICE)

  // 前件に届く例
  run refundFirstTest =
    initWith(2, true).then(read("refund")).then(commit("refund")).then(read("fault")).then(commit("fault")).expect(amounts == Map("refund" -> 2, "fault" -> 1))
  run faultFirstTest =
    initWith(2, true).then(read("fault")).then(commit("fault")).then(read("refund")).then(commit("refund")).expect(amounts == Map("refund" -> 0, "fault" -> 3))
  // BDD-TICKET-ISSUING-036：返金が読んだ後に、償いが先に確定する。
  run overlapTest =
    initWith(3, true).then(read("refund")).then(read("fault")).then(commit("fault")).then(commit("refund")).expect(amounts == Map("refund" -> 0, "fault" -> 3))
  // 無償で譲った券では、買った人に返し、持ち主に償う。互いに引かない。
  run differentPeopleTest =
    initWith(3, false).then(read("fault")).then(commit("fault")).then(read("refund")).then(commit("refund")).expect(amounts == Map("refund" -> 3, "fault" -> 3))
}
