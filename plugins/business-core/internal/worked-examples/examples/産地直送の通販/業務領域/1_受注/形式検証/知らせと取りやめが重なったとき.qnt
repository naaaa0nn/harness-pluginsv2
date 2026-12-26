// 知らせと取りやめの求めの判定が重なっても、客への答えが正しいか（直した後）。
//
// 確かめる決まりと、性質の名前：
//   BDD-PRODUCE-ORDER-005「最後の答えが無いこと」が確定までに変わる     finalNeverChanges、nothingAddedAfterFinal
//   BDD-PRODUCE-ORDER-006「取りやめを求められていないこと」が確定までに変わる   cancelIsRespected
//   状態不変条件1「最後の答えは、箱が出たかどうかと食い違わない」       answerMatchesBox（重なったときも成り立つ）
//
// 一つの判定を、行を読む一歩と、確定する一歩に分ける。間に、ほかの判定が先に確定できる。
// 直した後は、確定の時点の行で判定し直す。
//
// 捨てたもの：品、箱の数、日付、行の時点、別の注文。
// 取りやめを確認中に、もう一度取りやめを求められたときは、行を増やさず「確かめてから答えます」と返すと置いた。
//
//   quint verify "知らせと取りやめが重なったとき.qnt" --backend=tlc --invariants finalNeverChanges nothingAddedAfterFinal cancelIsRespected answerMatchesBox   → 違反なし
//   quint test "知らせと取りやめが重なったとき.qnt"   → 前件に届く例。どれも、読んだ後に行が変わる
module answerOverlap {
  pure val FINAL: Set[str] = Set("shipped", "undeliverable", "cancelled")
  type Rows = { promised: bool, asked: bool, final: str }      // 注文甲の行。final が "none" なら、最後の答えの行が無い
  type Read = { what: str, seen: Rows }                        // 判定の途中のもの。what は知らせの種類か "cancel"

  var rows: Rows
  var reads: Set[Read]       // 読んだが、まだ確定していない判定
  var said: str              // 客に最後に言ったこと。"nothing"、"promised"、"checking"、または FINAL のどれか
  var told: Set[str]         // 客に伝えた最後の答えの控え
  var addedAfterFinal: bool  // 最後の答えの後に、行を足したことがある
  var outcome: str           // 手配の決めた結果。"open"、"shipped"、"none"、"stopped"
  var notices: Set[str]      // 届きうる知らせ。同じ知らせが何度届いてもよい

  action init = all {
    rows' = { promised: false, asked: false, final: "none" }, reads' = Set(), said' = "nothing", told' = Set(),
    addedAfterFinal' = false, outcome' = "open", notices' = Set(),
  }
  action keepOrder = all { rows' = rows, reads' = reads, said' = said, told' = told, addedAfterFinal' = addedAfterFinal }
  action keepSourcing = all { outcome' = outcome, notices' = notices }

  // 手配の側の保証：用意できたと、最後の結果の一つを、いつ知らせてもよい。止めたは、求めが届いた後だけ。
  action sourcingReady = all { outcome == "open", notices' = notices.union(Set("ready")), outcome' = outcome, keepOrder }
  action sourcingEnds(result: str): bool = all {
    outcome == "open", result != "stopped" or rows.asked,
    outcome' = result, notices' = notices.union(Set(result)), keepOrder,
  }

  // 読んだ行から、次の行を決める（業務知識「知らせを受けた後の状態」「取りやめを求める」）。
  pure def judge(now: Rows, what: str): Rows =
    if (now.final != "none") now
    else if (what == "cancel") { ...now, asked: true }
    else if (what == "ready") (if (now.asked) now else { ...now, promised: true })
    else if (what == "shipped") { ...now, final: "shipped" }
    else { ...now, final: if (now.asked) "cancelled" else "undeliverable" }
  pure def answerOf(r: Rows): str =
    if (r.final != "none") r.final else if (r.asked) "checking" else if (r.promised) "promised" else "nothing"

  // 一歩目：行を読む。重なる判定は二つまでとした。調べる回数の上限であり、業務の上限ではない。
  action read(what: str): bool = all {
    what == "cancel" or notices.contains(what), reads.size() < 2,
    reads' = reads.union(Set({ what: what, seen: rows })),
    rows' = rows, said' = said, told' = told, addedAfterFinal' = addedAfterFinal, keepSourcing,
  }
  // 二歩目：確定する。読んだ行ではなく、確定の時点の行で判定し直す。
  action commit(r: Read): bool = {
    val after = judge(rows, r.what)
    all {
      reads.contains(r), reads' = reads.exclude(Set(r)), rows' = after, said' = answerOf(after),
      told' = if (after.final != "none") told.union(Set(after.final)) else told,
      addedAfterFinal' = (addedAfterFinal or (rows.final != "none" and after != rows)), keepSourcing,
    }
  }
  action commitAny = all { reads != Set(), { nondet r = reads.oneOf() commit(r) } }
  action stutter = all { keepOrder, keepSourcing }

  action step = {
    nondet result = Set("shipped", "none", "stopped").oneOf()
    nondet what = Set("ready", "shipped", "none", "stopped", "cancel").oneOf()
    any { sourcingReady, sourcingEnds(result), read(what), commitAny, stutter }
  }

  val finalNeverChanges = told.size() <= 1 and told.forall(a => a == said)
  val nothingAddedAfterFinal = not(addedAfterFinal)
  val cancelIsRespected = and {
    rows.final == "undeliverable" implies not(rows.asked),
    (rows.asked and rows.final == "none") implies said == "checking",
  }
  val answerMatchesBox = and {
    told.contains("shipped") implies outcome == "shipped",
    (told.contains("undeliverable") or told.contains("cancelled")) implies Set("none", "stopped").contains(outcome),
  }

  // 前件に届く例
  pure val START: Rows = { promised: false, asked: false, final: "none" }
  pure val PROMISED: Rows = { promised: true, asked: false, final: "none" }
  // BDD-PRODUCE-ORDER-005：「用意できた」が最後の答えは無いと読んだ後に、「用意できない」が先に確定する。
  run readyMeetsFinalTest =
    init.then(sourcingReady).then(sourcingEnds("none")).then(read("ready")).then(read("none"))
      .then(commit({ what: "none", seen: START })).then(commit({ what: "ready", seen: START }))
      .expect(rows == { promised: false, asked: false, final: "undeliverable" } and said == "undeliverable")
  // BDD-PRODUCE-ORDER-005：取りやめの求めが最後の答えは無いと読んだ後に、「出荷した」が先に確定する。
  run cancelMeetsShippedTest =
    init.then(sourcingEnds("shipped")).then(read("cancel")).then(read("shipped"))
      .then(commit({ what: "shipped", seen: START })).then(commit({ what: "cancel", seen: START }))
      .expect(not(rows.asked) and said == "shipped")
  // BDD-PRODUCE-ORDER-006：「用意できない」が求めは無いと読んだ後に、取りやめの求めが先に確定する。
  run noneMeetsCancelTest =
    init.then(sourcingReady).then(read("ready")).then(commit({ what: "ready", seen: START })).then(sourcingEnds("none"))
      .then(read("none")).then(read("cancel"))
      .then(commit({ what: "cancel", seen: PROMISED })).then(commit({ what: "none", seen: PROMISED }))
      .expect(rows.final == "cancelled" and said == "cancelled")
}
