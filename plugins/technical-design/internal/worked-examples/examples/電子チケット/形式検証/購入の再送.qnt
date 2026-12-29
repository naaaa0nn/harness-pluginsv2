module purchase_resend {
  // 一人が、同じ申込み1を二度以上、別の申込み2を送る。どちらも1枚で、一人の上限は1枚、残りは2枚。間に、持っている1枚を譲る。
  type State = { held: int, sold: int, done: Set[int], refused: Set[int], faults: Set[str] }
  type Rule = { noKey: bool, keepRefusal: bool }
  pure val NOW = { noKey: false, keepRefusal: false }
  var s: State
  action init = s' = { held: 0, sold: 0, done: Set(), refused: Set(), faults: Set() }

  // done は成立した依頼の結果。refused は検査用で、一度でも断った申込みを表す。いまの設計では使わない。
  pure def faultsOf(b: State, request: int, answer: str, after: State): Set[str] = {
    val again = b.done.contains(request)
    val meets = b.held < 1 and b.sold < 2
    Set(
      { name: "成立済みの申込みの再送で、答えか枚数が変わった", is: again and (answer != "成立" or after.sold != b.sold) },
      { name: "条件がそろっているのに断った", is: not(again) and meets and after.sold != b.sold + 1 },
      { name: "条件が欠けているのに成立した", is: not(again) and not(meets) and (answer == "成立" or after.sold != b.sold) },
    ).filter(f => f.is).map(f => f.name)
  }
  action buy(request: int, rule: Rule): bool = {
    val prior = s.done.contains(request) and not(rule.noKey)
    val ok = and { not(prior), s.held + 1 <= 1, s.sold + 1 <= 2, not(rule.keepRefusal and s.refused.contains(request)) }
    val after = { ...s, faults: Set(), held: s.held + (if (ok) 1 else 0), sold: s.sold + (if (ok) 1 else 0),
      done: if (ok) s.done.union(Set(request)) else s.done,
      refused: if (prior or ok) s.refused else s.refused.union(Set(request)) }
    s' = { ...after, faults: faultsOf(s, request, if (prior or ok) "成立" else "拒否", after) }
  }
  action give = all { s.held > 0, s' = { ...s, held: s.held - 1, faults: Set() } }
  action stepWith(rule: Rule): bool = any { buy(1, rule), buy(2, rule), give, s' = s }
  action step = stepWith(NOW)
  action noKeyStep = stepWith({ ...NOW, noKey: true })
  action keepRefusalStep = stepWith({ ...NOW, keepRefusal: true })

  val sameAnswer = not(s.faults.contains("成立済みの申込みの再送で、答えか枚数が変わった"))
  val acceptedWhenOk = not(s.faults.contains("条件がそろっているのに断った"))
  val refusedWhenNot = not(s.faults.contains("条件が欠けているのに成立した"))

  run resendTest = init.then(buy(1, NOW)).then(give).then(buy(1, NOW)).expect(s.sold == 1 and s.held == 0)
  run resendAfterRefusalTest = init.then(buy(1, NOW)).then(buy(2, NOW)).expect(s.sold == 1).then(give).then(buy(2, NOW)).expect(s.sold == 2)
}
