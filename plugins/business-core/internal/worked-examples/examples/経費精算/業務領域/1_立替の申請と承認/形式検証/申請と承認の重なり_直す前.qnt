// 申請と承認の重なり.qnt の決まりを、一つずつ外す。w が外した決まりの名前で、asAgreed は何も外さない。
// 状態と性質の意味は 申請と承認の重なり.qnt と同じである。結果は検証の記録.md にある。
module claim_overlap_before {
  // st は none（まだ無い）、pending（申請中）、denied（否認）、approved（承認）、cancelled（取消し）。
  // asking は申請の確定を待つ。edit は直した内容で、確定を待つ。seen は事業主が画面で見た内容。0 は無し。
  // okBody と okSeen は、承認した時の内容と、その時に事業主が見ていた内容（検査のためだけに持つ）。
  type Claim = { st: str, body: int, asking: bool, edit: int, seen: int, okBody: int, okSeen: int }
  pure val IDS: Set[int] = Set(1, 2)
  pure val EMPTY: Claim = { st: "none", body: 0, asking: false, edit: 0, seen: 0, okBody: 0, okSeen: 0 }
  var claims: int -> Claim
  var needless: bool       // 取り消していない立替が無いのに申請を断った（検査のためだけに持つ）
  var blindDenial: bool    // 事業主が見ていない内容を否認した（検査のためだけに持つ）

  pure def open(c: Claim): bool = c.st.in(Set("pending", "denied"))
  pure def live(c: Claim): bool = open(c) or c.st == "approved"
  def noOther(i: int): bool = IDS.exclude(Set(i)).forall(j => not(live(claims.get(j))))
  action update(i: int, c: Claim): bool = all { claims' = claims.set(i, c), needless' = needless, blindDenial' = blindDenial }

  action init = all { claims' = IDS.mapBy(_ => EMPTY), needless' = false, blindDenial' = false }
  // 従業員が申請する。取り消していない立替が無いと読み、確定する時にもう一度確かめる。
  action ask(i: int): bool = { val c = claims.get(i) all { c.st == "none", not(c.asking), noOther(i), update(i, { ...c, asking: true }) } }
  action submit(w: str, i: int): bool = {
    val c = claims.get(i)
    val noneEver = IDS.exclude(Set(i)).forall(j => claims.get(j).st == "none")
    val ok = if (w == "submitAsRead") true else if (w == "countCancelled") noneEver else noOther(i)
    all {
      c.asking,
      claims' = claims.set(i, if (ok) { ...c, asking: false, st: "pending", body: 1 } else { ...c, asking: false }),
      needless' = (needless or (not(ok) and noOther(i))),
      blindDenial' = blindDenial,
    }
  }
  // 従業員が直す。書き始めた後に承認されていれば、確定しない。
  action edit(i: int, b: int): bool = { val c = claims.get(i) all { open(c), c.edit == 0, update(i, { ...c, edit: b }) } }
  action save(w: str, i: int): bool = {
    val c = claims.get(i)
    all { c.edit > 0, update(i, if (open(c)) { ...c, edit: 0, st: "pending", body: c.edit } else { ...c, edit: 0, body: if (w == "saveAsRead") c.edit else c.body }) }
  }
  // 事業主が見て、承認か否認を決める。確定する時に申請中であることを確かめる。
  // 見た内容のままであることも確かめる。直されていれば、見直してから決める。
  action look(i: int): bool = { val c = claims.get(i) all { c.st == "pending", update(i, { ...c, seen: c.body }) } }
  action decide(w: str, i: int, yes: bool): bool = {
    val c = claims.get(i)
    all {
      c.seen > 0, c.st == "pending" or (w == "decideAsRead" and c.st == "approved"),
      c.seen == c.body or (yes and w == "approveUnseen") or (not(yes) and w == "denyUnseen"),
      claims' = claims.set(i, if (yes) { ...c, st: "approved", okBody: c.body, okSeen: c.seen } else { ...c, st: "denied" }),
      needless' = needless, blindDenial' = (blindDenial or (not(yes) and c.seen != c.body)),
    }
  }
  action cancel(i: int): bool = { val c = claims.get(i) all { c.st == "approved", update(i, { ...c, st: "cancelled" }) } }
  action stutter = all { claims' = claims, needless' = needless, blindDenial' = blindDenial }
  action plan(w: str): bool = {
    nondet i = IDS.oneOf()
    nondet b = Set(1, 2).oneOf()
    nondet yes = Set(true, false).oneOf()
    any { ask(i), submit(w, i), edit(i, b), save(w, i), look(i), decide(w, i, yes), cancel(i), stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")                // 決まりを外さない。どの性質も通る
  action stepSubmitAsRead = plan("submitAsRead")        // 申請を確定する時に、取り消していない立替が無いかを確かめ直さない
  action stepCountCancelled = plan("countCancelled")    // 取り消した立替も、同じ領収書の一件に数える
  action stepSaveAsRead = plan("saveAsRead")            // 修正を確定する時に、承認前かを確かめ直さない
  action stepDecideAsRead = plan("decideAsRead")        // 承認か否認を確定する時に、申請中かを確かめ直さない
  action stepApproveUnseen = plan("approveUnseen")      // 承認を確定する時に、見た内容のままかを確かめない
  action stepDenyUnseen = plan("denyUnseen")            // 否認を確定する時に、見た内容のままかを確かめない

  val oneLive = IDS.filter(i => live(claims.get(i))).size() <= 1
  val approvalKept = IDS.map(i => claims.get(i)).forall(c => c.okBody > 0 implies (c.st.in(Set("approved", "cancelled")) and c.body == c.okBody))
  val newAfterCancel = not(needless)
  val deniedAsSeen = not(blindDenial)
  val approvedAsSeen = IDS.map(i => claims.get(i)).forall(c => c.okBody == c.okSeen)
}
