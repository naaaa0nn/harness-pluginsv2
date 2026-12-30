module admission {
  // 同じチケットとエリア。入場の要求1から3と、退場の要求4・5が、どの順にも、何度でも届く。
  type State = {
    recordsLeaving: bool,  // 退場を記録するエリアか
    open: int,             // 退場の無い入場の行数
    left: int,             // 退場の付いた入場の行数
    inside: int,           // 実際に中にいる人数。DBは知らない
    done: Set[int],        // 成立した依頼の結果。断った依頼は残さない
    refused: Set[int],     // 検査用。一度でも断った要求
    faults: Set[str],      // 検査用。直前の要求で見つけた、決まりと違う結果
  }
  // 条件を外す所。どれも偽なら、いまの設計である。
  type Rule = { noUnique: bool, wholeUnique: bool, noEntryKey: bool, noExitKey: bool, keepRefusal: bool, exitAnywhere: bool }
  pure val NOW = { noUnique: false, wholeUnique: false, noEntryKey: false, noExitKey: false, keepRefusal: false, exitAnywhere: false }
  pure val ENTRIES = Set(1, 2, 3)
  pure val EXITS = Set(4, 5)
  var s: State

  pure def start(recordsLeaving: bool): State = { recordsLeaving: recordsLeaving, open: 0, left: 0, inside: 0,
    done: Set(), refused: Set(), faults: Set() }
  action init = { nondet r = Set(true, false).oneOf() s' = start(r) }

  // answer は「成立」「拒否」。決まりの文から、前の状態 b と後の状態 after を比べる。操作の条件は使い回さない。
  pure def faultsOf(b: State, request: int, answer: str, after: State): Set[str] = {
    val entry = ENTRIES.contains(request)
    val again = b.done.contains(request)
    // 入場は、だれも中にいると記録されていないときに成立する。退場は、記録するエリアで、中にいると記録されているときに成立する。
    val meets = if (entry) b.open == 0 and (b.recordsLeaving or b.left == 0) else b.recordsLeaving and b.open > 0
    val same = after.open == b.open and after.left == b.left
    Set(
      { name: "成立済みの要求の再送で、答えか記録が変わった", is: again and (answer != "成立" or not(same)) },
      { name: "条件がそろっているのに断った", is: not(again) and meets and (answer != "成立" or same) },
      { name: "条件が欠けているのに成立した", is: not(again) and not(meets) and (answer == "成立" or not(same)) },
    ).filter(f => f.is).map(f => f.name)
  }

  action enter(request: int, rule: Rule): bool = {
    val prior = s.done.contains(request) and not(rule.noEntryKey)
    val ok = and { not(prior), rule.noUnique or (s.open == 0 and (not(rule.wholeUnique) or s.left == 0)),
      not(rule.keepRefusal and s.refused.contains(request)) }
    val after = { ...s, faults: Set(), open: s.open + (if (ok) 1 else 0), inside: s.inside + (if (ok) 1 else 0),
      done: if (ok) s.done.union(Set(request)) else s.done,
      refused: if (prior or ok) s.refused else s.refused.union(Set(request)) }
    s' = { ...after, faults: faultsOf(s, request, if (prior or ok) "成立" else "拒否", after) }
  }
  // 出口の担当者は、外へ出る人のチケットだけを読む。再送では、だれも外へ出ない。
  action leave(request: int, rule: Rule): bool = {
    val resent = s.done.contains(request)
    val prior = resent and not(rule.noExitKey)
    val ok = and { not(prior), s.open > 0, s.recordsLeaving or rule.exitAnywhere }
    val after = { ...s, faults: Set(), open: s.open - (if (ok) 1 else 0), left: s.left + (if (ok) 1 else 0),
      inside: if (s.inside > 0 and not(resent)) s.inside - 1 else s.inside,
      done: if (ok) s.done.union(Set(request)) else s.done }
    s' = { ...after, faults: faultsOf(s, request, if (prior or ok) "成立" else "拒否", after) }
  }
  // 読み取られずに出る。
  action slipOut = all { s.inside > 0, s' = { ...s, inside: s.inside - 1, faults: Set() } }

  action stepWith(rule: Rule): bool = {
    nondet i = ENTRIES.oneOf()
    nondet o = EXITS.oneOf()
    any { enter(i, rule), leave(o, rule), slipOut, s' = s }
  }
  action step = stepWith(NOW)
  action noUniqueStep = stepWith({ ...NOW, noUnique: true })
  action wholeUniqueStep = stepWith({ ...NOW, wholeUnique: true })
  action noEntryKeyStep = stepWith({ ...NOW, noEntryKey: true })
  action noExitKeyStep = stepWith({ ...NOW, noExitKey: true })
  action keepRefusalStep = stepWith({ ...NOW, keepRefusal: true })
  action exitAnywhereStep = stepWith({ ...NOW, exitAnywhere: true })

  val oneInside = s.inside <= 1
  val sameAnswer = not(s.faults.contains("成立済みの要求の再送で、答えか記録が変わった"))
  val acceptedWhenOk = not(s.faults.contains("条件がそろっているのに断った"))
  val refusedWhenNot = not(s.faults.contains("条件が欠けているのに成立した"))

  action begin(recordsLeaving: bool): bool = s' = start(recordsLeaving)
  run replayTest = begin(false).then(enter(1, NOW)).then(enter(1, NOW)).expect(s.open == 1 and s.done == Set(1) and s.faults == Set())
  run secondGateTest = begin(true).then(enter(1, NOW)).then(enter(2, NOW)).expect(s.open == 1 and s.done == Set(1))
  // 退場を記録するエリアでは、退場の後に、別の要求でも、前に断られた要求の再送でも入場できる。
  run returnTest = begin(true).then(enter(1, NOW)).then(enter(2, NOW)).then(leave(4, NOW)).then(enter(2, NOW)).expect(s.done == Set(1, 2, 4) and s.inside == 1)
  run onceTest = begin(false).then(enter(1, NOW)).then(leave(4, NOW)).then(enter(2, NOW)).expect(s.done == Set(1))
  run lateExitTest = begin(true).then(enter(1, NOW)).then(leave(4, NOW)).then(enter(2, NOW)).then(leave(4, NOW)).expect(s.open == 1 and s.inside == 1)
}
