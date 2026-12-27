// 申告した後に内訳が何度も変わっても、片付いていない違いを片付いたと示さないか（条件を外したもの）。
// 状態、数、捨てたもの、性質と決まりの対応は「違いと決定と申告の順序.qnt」と同じである。決まりを一つだけ外した五つの案を並べる。
//
//   quint run "違いと決定と申告の順序_直す前.qnt" --step=stepDecidedYear --invariant=settledOnlyWhenDecided
//     → 違反。一度「直さない」と決めた年は片付いたとすると、後から見つかった違いが隠れる（状態不変条件3）。
//   quint run "違いと決定と申告の順序_直す前.qnt" --step=stepByTotal --invariant=settledOnlyWhenDecided
//     → 違反。合計だけを比べると、打ち消し合う二つの違いが隠れる（導出「申告した内容との違い」）。
//   quint run "違いと決定と申告の順序_直す前.qnt" --step=stepKeepSettles --invariant=underpaidStaysOpen
//     → 違反。税金が少なすぎても、「直さない」と決めれば片付いたとする（状態不変条件4）。
//   quint run "違いと決定と申告の順序_直す前.qnt" --step=stepClaimAtOnce --invariant=filedMatchesOffice
//     → 違反。請求を出した時に申告した内容を替えると、認められていない金額を、申告した金額として示す（導出「申告した内容」）。
//   quint run "違いと決定と申告の順序_直す前.qnt" --step=stepClaimWhole --invariant=filedMatchesOffice
//     → 違反。認められた請求の内容で全部の行を替えると、請求の後に出した修正申告の行が、前の金額に戻る（導出「申告した内容」）。
module differences_and_filings_before {
  type Content = { prop: int, rent: int }
  // 効いた申告の一件。確定申告と修正申告はすべての行に、請求は認められた行にだけ効く。
  type Effect = { content: Content, lines: Set[str] }
  type Decision = { choice: str, effect: str, filed: Content, now: Content }
  type Claim = { waiting: bool, content: Content, lines: Set[str] }
  pure val LINES: Set[str] = Set("小道具", "家賃")
  // 金額は、違いの向きと打ち消し合いが分かる最小の数にした。小道具は0から1へ増え、家賃は3から2か1へ減りうる。
  pure val CONTENTS: Set[Content] = tuples(Set(0, 1), Set(1, 2, 3)).map(((p, r)) => { prop: p, rent: r })
  pure val FIRST: Content = { prop: 0, rent: 3 }
  pure val NO_CLAIM: Claim = { waiting: false, content: FIRST, lines: Set() }
  pure val NO_DECISION: Decision = { choice: "none", effect: "none", filed: FIRST, now: FIRST }
  pure val MOST_FILINGS: int = 3                // 探索の上限。業務の上限ではない

  pure def total(c: Content): int = c.prop + c.rent
  pure def amount(c: Content, line: str): int = if (line == "小道具") c.prop else c.rent
  pure def differing(a: Content, b: Content): Set[str] = LINES.filter(l => amount(a, l) != amount(b, l))
  pure def replaced(base: Content, by: Content, lines: Set[str]): Content =
    { prop: if (lines.contains("小道具")) by.prop else base.prop, rent: if (lines.contains("家賃")) by.rent else base.rent }
  // 行ごとに、最後に効いた申告の金額をとる。
  pure def inForceOf(es: List[Effect]): Content = es.foldl(FIRST, (c, e) => replaced(c, e.content, e.lines))

  var now: Content             // いまの正しい内訳
  var effects: List[Effect]    // 記録に残る、効いた申告
  var filings: int             // 出した申告と請求の数（探索の上限のためだけに持つ）
  var claim: Claim             // 結果を待っている更正の請求
  var last: Decision           // 最後の決定
  var phase: str               // "期限まで"、"期限の後"、"請求の期限の後"
  var moves: bool              // 経費が変わると、税金か繰り越す赤字も変わる年か。途中で変わらない
  var mode: str                // どの案を試しているか
  var office: Content          // 税務署の側で効いている内容（検査のためだけに持つ）
  var kept: { filed: Content, now: Content } // 最後の決定が「直さない」なら、その時に槙野が見ていた、申告した内容と正しい内訳（検査のためだけに持つ）

  val filed = inForceOf(effects)
  def effectOf(f: Content, n: Content): str =
    if (not(moves) or total(f) == total(n)) "変わらない" else if (total(n) < total(f)) "少なすぎた" else "多すぎた"

  action init = { nondet m = Set(true, false).oneOf() all { mode' = "", initWith(m) } }
  action initWith(m: bool): bool = all {
    now' = FIRST, effects' = [], filings' = 0, claim' = NO_CLAIM, last' = NO_DECISION,
    phase' = "期限まで", moves' = m, office' = FIRST, kept' = { filed: FIRST, now: FIRST },
  }
  action keepFiling = all { effects' = effects, filings' = filings, claim' = claim, office' = office }
  action keepDecision = all { last' = last, kept' = kept }
  action keepWorld = all { phase' = phase, moves' = moves }

  // 明細が届く、割合の誤りが分かるなどして、正しい内訳が変わる。元に戻ることもある。
  action change(c: Content): bool = all { c != now, now' = c, keepFiling, keepDecision, keepWorld }
  action pass = all {
    phase' = if (phase == "期限まで") "期限の後" else "請求の期限の後", moves' = moves, now' = now, keepFiling, keepDecision,
  }
  // 期限までの申告と、期限の後の修正申告。前に締めた古い内容で出してしまうこともあるので、どの内容でも出せるとする。
  action submit(c: Content): bool = all {
    filings < MOST_FILINGS, filings' = filings + 1,
    effects' = effects.append({ content: c, lines: LINES }), office' = c,
    claim' = claim, now' = now, keepDecision, keepWorld,
  }

  // 更正の請求。出しただけでは、申告した内容は変わらない。
  action sendClaim(c: Content, atOnce: bool): bool = all {
    phase == "期限の後", effects.length() > 0, not(claim.waiting), filings < MOST_FILINGS, filings' = filings + 1,
    differing(filed, c).size() > 0, claim' = { waiting: true, content: c, lines: differing(filed, c) },
    effects' = if (atOnce) effects.append({ content: c, lines: LINES }) else effects,
    office' = office, now' = now, keepDecision, keepWorld,
  }
  // 税務署の知らせ。認めた行が、全部、一部、無しのどれのこともある。
  action answer(lines: Set[str], whole: bool): bool = all {
    claim.waiting, lines.subseteq(claim.lines), claim' = NO_CLAIM, filings' = filings,
    office' = replaced(office, claim.content, lines),
    effects' = if (lines == Set()) effects else effects.append({ content: claim.content, lines: if (whole) LINES else lines }),
    // 答えが届いたら、前の決定は効かない。残った違いは、あらためて決める。
    last' = NO_DECISION, kept' = { filed: FIRST, now: FIRST }, now' = now, keepWorld,
  }
  // 税務署の更正。請求が無くても、税務署が決め直した行だけが、税務署の決めた内容になる。前の決定は消さない。
  action reassess(c: Content, lines: Set[str]): bool = all {
    effects.length() > 0, filings < MOST_FILINGS, filings' = filings + 1,
    lines.exists(l => amount(c, l) != amount(filed, l)),
    effects' = effects.append({ content: c, lines: lines }), office' = replaced(office, c, lines),
    claim' = claim, now' = now, keepDecision, keepWorld,
  }
  action decide(choice: str): bool = {
    val e = effectOf(filed, now)
    all {
      effects.length() > 0, filed != now, not(claim.waiting),
      choice == "直す" implies e != "変わらない" and not(e == "多すぎた" and phase == "請求の期限の後"),
      last' = { choice: choice, effect: e, filed: filed, now: now },
      kept' = if (choice == "直さない") { filed: filed, now: now } else { filed: FIRST, now: FIRST },
      now' = now, keepFiling, keepWorld,
    }
  }
  action stutter = all { now' = now, keepFiling, keepDecision, keepWorld }

  // 案ごとに、「片付いているか」の求め方と、請求の効き方を一つだけ替える。
  action stepWith(m: str): bool = {
    nondet c = CONTENTS.oneOf()
    nondet choice = Set("直す", "直さない").oneOf()
    nondet lines = LINES.powerset().oneOf()
    all {
      mode' = m,
      any { change(c), pass, submit(c), sendClaim(c, m == "案4"), answer(lines, m == "案5"), decide(choice), reassess(c, lines), stutter },
    }
  }
  action step = stepDecidedYear
  // 案1：一度「直さない」と決めたら、違いが変わっても片付いたとする。
  action stepDecidedYear = stepWith("案1")
  // 案2：違いの有無を、合計だけで判定する。
  action stepByTotal = stepWith("案2")
  // 案3：税金が少なすぎても、「直さない」と決めれば片付いたとする。
  action stepKeepSettles = stepWith("案3")
  // 案4：更正の請求を出した時に、申告した内容を替える。
  action stepClaimAtOnce = stepWith("案4")
  // 案5：請求が一行でも認められたら、請求した内容で全部の行を替える。
  action stepClaimWhole = stepWith("案5")

  val settled = effects.length() > 0 and not(claim.waiting) and or {
    filed == now,
    mode == "案2" and total(filed) == total(now),
    and {
      mode == "案1" or (last.filed == filed and last.now == now),
      last.choice == "直さない",
      mode == "案3" or last.effect != "少なすぎた",
    },
    phase == "請求の期限の後" and total(now) > total(filed),
  }

  // 納めた税金が少なすぎる間は、何を決めても、片付いたと示さない。
  val underpaidStaysOpen = (moves and total(now) < total(office)) implies not(settled)
  // 片付いたと示すのは、違いが一行も無いか、いまと同じ違いを見て「直さない」と決めたか、もう請求できないときだけである。
  val settledOnlyWhenDecided = settled implies or {
    office == now, kept == { filed: office, now: now }, phase == "請求の期限の後" and total(now) > total(office),
  }
  // 記録から求めた「申告した内容」が、税務署の側で効いている内容と同じである。
  val filedMatchesOffice = filed == office
}
