module purchase_resend {
  // 一人が、要求キー1と2の申込みを、何度でも送る。一人の上限は2枚、残りは4枚。間に、持っている1枚を譲る。
  // 同じキーで、枚数の違う申込みが届くこともある。
  type State = {
    held: int, sold: int,
    done: Set[(int, int)],     // 成立した依頼の結果。要求キーと、枚数。断った依頼は残さない
    refused: Set[int],         // 検査用。一度でも断った要求キー
    answer: str,               // 直前の依頼への答え。「成立」「拒否」。ほかの操作の後は空
    faults: Set[str],          // 検査用。直前の依頼で見つけた、決まりと違う結果
  }
  // 条件を外す所。どれも偽なら、いまの設計である。
  type Rule = { noKey: bool, keepRefusal: bool, noContent: bool, sellOther: bool }
  pure val NOW = { noKey: false, keepRefusal: false, noContent: false, sellOther: false }
  var s: State
  action init = s' = { held: 0, sold: 0, done: Set(), refused: Set(), answer: "", faults: Set() }

  // 決まりの文から、前の状態 b と後の状態 after を比べる。操作の条件は使い回さない。
  pure def faultsOf(b: State, request: int, count: int, after: State): Set[str] = {
    val again = b.done.contains((request, count))
    val other = b.done.exists(d => d._1 == request and d._2 != count)
    val meets = b.held + count < 3 and b.sold + count < 5
    val same = after.sold == b.sold and after.held == b.held and after.done == b.done
    Set(
      { name: "成立済みの申込みの再送で、答えか枚数が変わった", is: again and (after.answer != "成立" or not(same)) },
      { name: "成立済みの申込みと同じキーで内容が違うのに、拒否しなかった", is: other and (after.answer != "拒否" or not(same)) },
      { name: "条件がそろっているのに断った", is: not(again) and not(other) and meets and (after.answer != "成立" or after.sold != b.sold + count) },
      { name: "条件が欠けているのに成立した", is: not(again) and not(other) and not(meets) and (after.answer != "拒否" or not(same)) },
    ).filter(f => f.is).map(f => f.name)
  }
  action buy(request: int, count: int, rule: Rule): bool = {
    val found = s.done.filter(d => d._1 == request and not(rule.noKey))
    val prior = found.exists(d => d._2 == count or rule.noContent)
    val ok = and { found == Set() or (rule.sellOther and not(prior)), s.held + count <= 2, s.sold + count <= 4,
      not(rule.keepRefusal and s.refused.contains(request)) }
    val after = { ...s, faults: Set(), answer: if (prior or ok) "成立" else "拒否",
      held: s.held + (if (ok) count else 0), sold: s.sold + (if (ok) count else 0),
      done: if (ok) s.done.union(Set((request, count))) else s.done,
      refused: if (prior or ok) s.refused else s.refused.union(Set(request)) }
    s' = { ...after, faults: faultsOf(s, request, count, after) }
  }
  action give = all { s.held > 0, s' = { ...s, held: s.held - 1, answer: "", faults: Set() } }
  action stepWith(rule: Rule): bool = {
    nondet request = Set(1, 2).oneOf()
    nondet count = Set(1, 2).oneOf()
    any { buy(request, count, rule), give, s' = s }
  }
  action step = stepWith(NOW)
  action noKeyStep = stepWith({ ...NOW, noKey: true })
  action keepRefusalStep = stepWith({ ...NOW, keepRefusal: true })
  action noContentStep = stepWith({ ...NOW, noContent: true })
  action sellOtherStep = stepWith({ ...NOW, sellOther: true })

  val sameAnswer = not(s.faults.contains("成立済みの申込みの再送で、答えか枚数が変わった"))
  val otherRefused = not(s.faults.contains("成立済みの申込みと同じキーで内容が違うのに、拒否しなかった"))
  val acceptedWhenOk = not(s.faults.contains("条件がそろっているのに断った"))
  val refusedWhenNot = not(s.faults.contains("条件が欠けているのに成立した"))

  run resendTest = init.then(buy(1, 2, NOW)).then(give).then(buy(1, 2, NOW)).expect(s.answer == "成立" and s.sold == 2 and s.held == 1)
  run resendAfterRefusalTest = init.then(buy(1, 2, NOW)).then(buy(2, 1, NOW)).expect(s.answer == "拒否" and s.sold == 2)
    .then(give).then(buy(2, 1, NOW)).expect(s.answer == "成立" and s.sold == 3)
  run otherContentTest = init.then(buy(1, 1, NOW)).then(buy(1, 2, NOW)).expect(s.answer == "拒否" and s.sold == 1)
    .then(give).then(buy(1, 2, NOW)).expect(s.answer == "拒否" and s.sold == 1)
}
