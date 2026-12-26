// 知らせがどの順に届いても、客への最後の答えが変わらず、箱と合うか（直した後）。
//
// 確かめる決まり（受注の業務知識）と、性質の名前：
//   状態不変条件1「最後の答えは、箱が出たかどうかと食い違わない」             answerMatchesBox
//   遷移制約「発送した、届けられない、取りやめたからは、どこへも移らない」   finalNeverChanges
// 知らせと取りやめの求めの判定が重なることは「知らせと取りやめが重なったとき.qnt」で調べる。ここでは一件ずつ確定する。
//
// 捨てたもの：品、箱の数、日付、どの農園か。答えは、届いた知らせと今の状態だけで決まるからである。
// 手配の側は中身を持たない。「最後の結果は一つだけ」「止めたは、求めた後だけ」という保証だけを置く。
//
//   quint verify "最後の答え.qnt" --backend=tlc --invariants finalNeverChanges answerMatchesBox   → 違反なし
//   quint test "最後の答え.qnt"                                                                → 前件に届く例
module answer {
  pure val FINAL: Set[str] = Set("shipped", "undeliverable", "cancelled")

  var order: str          // "waiting"、"promised"、"checking"、または FINAL のどれか
  var told: Set[str]      // 客に伝えた最後の答えの控え
  var asked: bool         // 取りやめの求めを、手配に出した
  var outcome: str        // 手配の決めた結果。"open"、"shipped"、"none"、"stopped"
  var notices: Set[str]   // 届く途中と、届いた後にもう一度届きうる知らせ

  action init = all { order' = "waiting", told' = Set(), asked' = false, outcome' = "open", notices' = Set() }

  // 手配の側の保証：用意できたと、最後の結果の一つを、いつ知らせてもよい。
  action sourcingReady = all {
    outcome == "open", notices' = notices.union(Set("ready")),
    order' = order, told' = told, asked' = asked, outcome' = outcome,
  }
  action sourcingEnds(result: str): bool = all {
    outcome == "open", result != "stopped" or asked,
    outcome' = result, notices' = notices.union(Set(result)),
    order' = order, told' = told, asked' = asked,
  }

  pure def answerAfter(now: str, notice: str): str =
    if (FINAL.contains(now)) now
    else if (notice == "shipped") "shipped"
    else if (notice == "ready") (if (now == "waiting") "promised" else now)
    else if (now == "checking") "cancelled"
    else "undeliverable"

  action receive(notice: str): bool = all {
    notices.contains(notice),
    order' = answerAfter(order, notice),
    told' = if (FINAL.contains(answerAfter(order, notice))) told.union(Set(answerAfter(order, notice))) else told,
    asked' = asked, outcome' = outcome, notices' = notices,
  }
  action askCancel = all {
    order == "waiting" or order == "promised",
    order' = "checking", asked' = true, told' = told, outcome' = outcome, notices' = notices,
  }
  action stutter = all { order' = order, told' = told, asked' = asked, outcome' = outcome, notices' = notices }

  action step = {
    nondet result = Set("shipped", "none", "stopped").oneOf()
    nondet notice = Set("ready", "shipped", "none", "stopped").oneOf()
    any { sourcingReady, sourcingEnds(result), receive(notice), askCancel, stutter }
  }

  val finalNeverChanges = told.size() <= 1 and told.forall(a => a == order)
  val answerMatchesBox = and {
    order == "shipped" implies outcome == "shipped",
    Set("undeliverable", "cancelled").contains(order) implies Set("none", "stopped").contains(outcome),
  }

  // 前件に届く例
  run readyArrivesLastTest =
    init.then(sourcingReady).then(sourcingEnds("none")).then(receive("none")).then(receive("ready"))
      .expect(order == "undeliverable")
  run cancelMeetsShippedTest =
    init.then(sourcingReady).then(receive("ready")).then(askCancel).then(sourcingEnds("shipped")).then(receive("shipped"))
      .expect(order == "shipped" and asked)
  run promiseIsBrokenTest =
    init.then(sourcingReady).then(receive("ready")).then(sourcingEnds("none")).then(receive("none"))
      .expect(order == "undeliverable")
}
