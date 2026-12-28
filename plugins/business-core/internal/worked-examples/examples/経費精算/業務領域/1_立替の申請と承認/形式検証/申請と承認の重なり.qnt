// 同じ領収書の申請が重なるとき、承認と申請の修正が重なるときに、一件の立替と承認した内容を取り違えないか。
// 決まり：立替の申請と承認の業務知識の「申請できる条件」「立替を直せる条件」「認めるか断るかを決められる条件」「取り消せる条件」。
//
//   oneLive          取消し済みでない立替は、同じ領収書に一件までである
//   approvalKept     承認した立替は、承認か取消しのままで、内容も変わらない
//   newAfterCancel   取り消していない立替が無いのに、申請を断らない
//   approvedAsSeen   承認した内容は、事業主が見た内容である
//   deniedAsSeen     否認した内容は、事業主が見た内容である
//
// 領収書は一枚で、申請は二つまで。申請の内容は二通りとし、額や使い道の違いを表す。
module claim_overlap {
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
  action submit(i: int): bool = {
    val c = claims.get(i)
    val ok = noOther(i)
    all {
      c.asking,
      claims' = claims.set(i, if (ok) { ...c, asking: false, st: "pending", body: 1 } else { ...c, asking: false }),
      needless' = (needless or (not(ok) and noOther(i))),
      blindDenial' = blindDenial,
    }
  }
  // 従業員が直す。書き始めた後に承認されていれば、確定しない。
  action edit(i: int, b: int): bool = { val c = claims.get(i) all { open(c), c.edit == 0, update(i, { ...c, edit: b }) } }
  action save(i: int): bool = {
    val c = claims.get(i)
    all { c.edit > 0, update(i, if (open(c)) { ...c, edit: 0, st: "pending", body: c.edit } else { ...c, edit: 0 }) }
  }
  // 事業主が見て、承認か否認を決める。確定する時に申請中であることを確かめる。
  // 見た内容のままであることも確かめる。直されていれば、見直してから決める。
  action look(i: int): bool = { val c = claims.get(i) all { c.st == "pending", update(i, { ...c, seen: c.body }) } }
  action decide(i: int, yes: bool): bool = {
    val c = claims.get(i)
    all {
      c.seen > 0, c.st == "pending", c.seen == c.body,
      claims' = claims.set(i, if (yes) { ...c, st: "approved", okBody: c.body, okSeen: c.seen } else { ...c, st: "denied" }),
      needless' = needless, blindDenial' = (blindDenial or (not(yes) and c.seen != c.body)),
    }
  }
  action cancel(i: int): bool = { val c = claims.get(i) all { c.st == "approved", update(i, { ...c, st: "cancelled" }) } }
  action stutter = all { claims' = claims, needless' = needless, blindDenial' = blindDenial }
  action step = {
    nondet i = IDS.oneOf()
    nondet b = Set(1, 2).oneOf()
    nondet yes = Set(true, false).oneOf()
    any { ask(i), submit(i), edit(i, b), save(i), look(i), decide(i, yes), cancel(i), stutter }
  }

  val oneLive = IDS.filter(i => live(claims.get(i))).size() <= 1
  val approvalKept = IDS.map(i => claims.get(i)).forall(c => c.okBody > 0 implies (c.st.in(Set("approved", "cancelled")) and c.body == c.okBody))
  val newAfterCancel = not(needless)
  val deniedAsSeen = not(blindDenial)
  val approvedAsSeen = IDS.map(i => claims.get(i)).forall(c => c.okBody == c.okSeen)

  // 断られ、直して承認される。
  run deniedThenApprovedTest = init.then(ask(1)).then(submit(1)).then(look(1)).then(decide(1, false)).then(edit(1, 2)).then(save(1))
    .then(look(1)).then(decide(1, true)).expect(claims.get(1).st == "approved" and claims.get(1).okBody == 2)
  // 取り消した後、同じ領収書で新しく申請する。
  run cancelledThenNewTest = init.then(ask(1)).then(submit(1)).then(look(1)).then(decide(1, true)).then(cancel(1))
    .then(ask(2)).then(submit(2)).expect(claims.get(2).st == "pending")
  // 二つの申請が、どちらも取り消していない立替は無いと読む。一件だけ成立する。
  run bothAskTest = init.then(ask(1)).then(ask(2)).then(submit(1)).then(submit(2)).expect(claims.get(1).st == "pending" and claims.get(2).st == "none")
  // 直している間に承認される。承認した内容は変わらない。
  run approvedWhileEditingTest = init.then(ask(1)).then(submit(1)).then(look(1)).then(edit(1, 2)).then(decide(1, true)).then(save(1))
    .expect(claims.get(1).st == "approved" and claims.get(1).body == 1)
  // 事業主が見た後に直される。そのままでは承認できない。
  run editedAfterLookTest = init.then(ask(1)).then(submit(1)).then(look(1)).then(edit(1, 2)).then(save(1)).then(decide(1, true)).fail()
  // 否認も同じである。
  run editedBeforeDenialTest = init.then(ask(1)).then(submit(1)).then(look(1)).then(edit(1, 2)).then(save(1)).then(decide(1, false)).fail()
  // 直した内容を見れば、承認できる。
  run lookedAgainTest = init.then(ask(1)).then(submit(1)).then(look(1)).then(edit(1, 2)).then(save(1)).then(look(1)).then(decide(1, true))
    .expect(claims.get(1).okSeen == 2 and claims.get(1).okBody == 2)
}
