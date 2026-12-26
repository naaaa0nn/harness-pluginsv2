// 知らせと取りやめの求めの判定が重なっても、客への答えが正しいか（直す前）。
// 状態、置いた保証、捨てたものは「知らせと取りやめが重なったとき.qnt」と同じである。
// 確定の時点で判定し直す二つの事実のうち、一つだけを、読んだ時の値のまま使う。
//
//   quint verify "知らせと取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepFinalAsRead --invariants finalNeverChanges
//     → 違反。最後の答えを伝えた客に、別の答えを言う（BDD-PRODUCE-ORDER-005）。
//   quint verify "知らせと取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepFinalAsRead --invariants nothingAddedAfterFinal
//     → 違反。最後の答えの後に、行が増えるか変わる（BDD-PRODUCE-ORDER-005）。
//   quint verify "知らせと取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepAskedAsRead --invariants cancelIsRespected
//     → 違反。取りやめを求めた客に、届けられないと詫びるか、「届きます」と答える（BDD-PRODUCE-ORDER-006）。
//   quint verify "知らせと取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepAskedAsRead --invariants finalNeverChanges nothingAddedAfterFinal answerMatchesBox
//     → 違反なし。答えが変わることと、箱と合うことだけを見ていると、答えの理由の誤りに気づけない。
module answerOverlapBefore {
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
  // 二歩目：確定する。確定の時点の行で判定し直すが、asRead に挙げた事実だけは、読んだ時の値のまま使う。
  action commit(r: Read, asRead: Set[str]): bool = {
    val base = {
      promised: rows.promised, asked: if (asRead.contains("asked")) r.seen.asked else rows.asked,
      final: if (asRead.contains("final")) r.seen.final else rows.final,
    }
    val decided = judge(base, r.what)
    val after = {
      promised: decided.promised, asked: rows.asked or decided.asked,
      final: if (decided.final != "none") decided.final else rows.final,
    }
    all {
      reads.contains(r), reads' = reads.exclude(Set(r)), rows' = after, said' = answerOf(decided),
      told' = if (decided.final != "none") told.union(Set(decided.final)) else told,
      addedAfterFinal' = (addedAfterFinal or (rows.final != "none" and after != rows)), keepSourcing,
    }
  }
  action commitAny(asRead: Set[str]): bool = all { reads != Set(), { nondet r = reads.oneOf() commit(r, asRead) } }
  action stutter = all { keepOrder, keepSourcing }

  action others = {
    nondet result = Set("shipped", "none", "stopped").oneOf()
    nondet what = Set("ready", "shipped", "none", "stopped", "cancel").oneOf()
    any { sourcingReady, sourcingEnds(result), read(what), stutter }
  }
  action step = stepFinalAsRead
  // 最後の答えが無いことだけを、読んだ時のまま使う。
  action stepFinalAsRead = any { others, commitAny(Set("final")) }
  // 取りやめを求められていないことだけを、読んだ時のまま使う。
  action stepAskedAsRead = any { others, commitAny(Set("asked")) }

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
}
