// 知らせがどの順に届いても、客への最後の答えが変わらないか（直す前）。
// 状態、置いた保証、捨てたものは「最後の答え.qnt」と同じである。答え方だけが違う二つの案を並べる。
// 遷移制約を finalNeverChanges で、状態不変条件1を answerMatchesBox で調べる。
//
//   quint run "最後の答え_直す前.qnt" --step=stepLatestWins --invariant=finalNeverChanges
//     → 違反。届いた知らせをそのまま答えにすると、届けられないと答えた客に「届きます」と答え直す。
//   quint run "最後の答え_直す前.qnt" --step=stepCancelAtOnce --invariant=answerMatchesBox
//     → 違反。確かめずに取りやめたと答えると、箱が出ているか、これから出る。
module answerBefore {
  pure val FINAL: Set[str] = Set("shipped", "undeliverable", "cancelled")

  var order: str
  var told: Set[str]
  var asked: bool
  var outcome: str
  var notices: Set[str]

  action init = all { order' = "waiting", told' = Set(), asked' = false, outcome' = "open", notices' = Set() }

  action sourcingReady = all {
    outcome == "open", notices' = notices.union(Set("ready")),
    order' = order, told' = told, asked' = asked, outcome' = outcome,
  }
  action sourcingEnds(result: str): bool = all {
    outcome == "open", result != "stopped" or asked,
    outcome' = result, notices' = notices.union(Set(result)),
    order' = order, told' = told, asked' = asked,
  }
  action answer(value: str): bool = all {
    order' = value, told' = if (FINAL.contains(value)) told.union(Set(value)) else told,
    outcome' = outcome, notices' = notices,
  }

  pure def asArrived(notice: str): str =
    if (notice == "ready") "promised" else if (notice == "shipped") "shipped"
    else if (notice == "stopped") "cancelled" else "undeliverable"

  // 案1：届いた知らせを、いつでもそのまま答えにする。
  action receiveLatest(notice: str): bool = all { notices.contains(notice), asked' = asked, answer(asArrived(notice)) }
  // 案2：取りやめを求められたら、その場で取りやめたと答える。最後の答えは変えない。
  action cancelAtOnce = all { not(FINAL.contains(order)), asked' = true, answer("cancelled") }
  action receiveUnlessFinal(notice: str): bool = all {
    notices.contains(notice), not(FINAL.contains(order)), asked' = asked, answer(asArrived(notice)),
  }

  action sourcing = { nondet result = Set("shipped", "none", "stopped").oneOf() any { sourcingReady, sourcingEnds(result) } }
  action step = stepLatestWins
  action stepLatestWins = { nondet n = Set("ready", "shipped", "none", "stopped").oneOf() any { sourcing, receiveLatest(n) } }
  action stepCancelAtOnce = { nondet n = Set("ready", "shipped", "none", "stopped").oneOf() any { sourcing, receiveUnlessFinal(n), cancelAtOnce } }

  val finalNeverChanges = told.size() <= 1 and told.forall(a => a == order)
  val answerMatchesBox = and {
    order == "shipped" implies outcome == "shipped",
    Set("undeliverable", "cancelled").contains(order) implies Set("none", "stopped").contains(outcome),
  }
}
