// 申請、修正、承認、否認、取消しがどの順に重なっても、同じ支払いを二度承認せず、承認した内容が変わらないかを調べる。
// 検証する資料：立替の申請と承認の業務知識、立替の申請と承認の永続化。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 領収書は二枚、申請は二件まで。従業員は二人（1と2）、事業主は一人（9）。
// 内容は、申請できる条件を満たす二通り（1と2）と、満たさない一通り（0）とする。
module claim_overlap {
  // st は、「申請中」「否認」「承認」「取消し」のどれかである。申請する前は「立替が無い」、申請を送ってから答えが決まるまでは「申請の答えを待つ」とする。
  // writing は、修正できる状態だと読んで、修正を書いている間。
  // seen は、事業主が画面で見た内容。まだ見ていなければ -1。sawFree は、申請を始めた時に、取り消していない立替が無いと読んだか。
  // okSeen は、承認した時に事業主が見ていた内容。承認したことが無ければ -1。okAll は、支払額の全額を承認したか。
  // why は、否認理由か取消し理由。二通り（1と2）あり、0 は無いことを表す。
  type Claim = { st: str, owner: int, receipt: int, body: int, sawFree: bool, writing: bool, seen: int, okSeen: int, okAll: bool, why: int }
  pure val IDS: Set[int] = Set(1, 2)
  pure val BOSS: int = 9
  pure val PEOPLE: Set[int] = Set(1, 2, BOSS)
  pure val EMPTY: Claim = { st: "立替が無い", owner: 0, receipt: 0, body: 0, sawFree: false, writing: false, seen: -1, okSeen: -1, okAll: true, why: 0 }

  var claims: int -> Claim
  // ここから下は、検査のためだけに持つ。
  var lost: bool          // 立替が消えたか、申請者、領収書、承認、取消しが書き換わったことがある
  var stranger: bool      // してよい人でない人が、立替を変えたことがある
  var needless: bool      // 条件がそろっているのに断ったことがある
  var careless: bool      // 条件が欠けているのに受けたことがある
  var blindDenial: bool   // 事業主が見ていない内容を否認したことがある
  var deaf: bool          // もう望んだ結果になっているのに、そう答えなかったことがある
  var hasty: bool         // 望んだ結果になっていないのに、もうそうなっていると答えたことがある

  // ---- 導く値 ----
  pure def placed(c: Claim): bool = not(c.st.in(Set("立替が無い", "申請の答えを待つ")))      // 立替である
  // 立替の申請と承認の業務知識「申請の条件」：否認された立替も、「取り消していない立替」に含まれる。
  pure def live(c: Claim): bool = placed(c) and c.st != "取消し"          // 取り消していない立替
  pure def open(c: Claim): bool = c.st.in(Set("申請中", "否認"))
  pure def wasApproved(c: Claim): bool = c.okSeen != -1
  def noLive(i: int, r: int): bool = IDS.forall(j => j == i or not(live(claims.get(j))) or claims.get(j).receipt != r)

  // ---- 操作の前と後の比べ方。操作の条件とは別に書く ----
  pure def stays(a: Claim, b: Claim): bool = placed(a) implies and {
    placed(b), a.owner == b.owner, a.receipt == b.receipt,
    a.st == "承認" implies b.st.in(Set("承認", "取消し")),
    a.st == "取消し" implies b == { ...a, writing: b.writing, seen: b.seen },
  }
  pure def rightPerson(a: Claim, b: Claim, who: int): bool = and {
    (placed(a) and a.body != b.body) implies who == a.owner,
    (a.st != b.st and b.st.in(Set("承認", "否認", "取消し"))) implies who == BOSS,
  }
  // must は、受けるべき場面か。操作の条件（may…）を使わず、状態の名前から書き直す。ok は、実際に受けたか。
  def receiptIsFree(i: int, r: int): bool =
    IDS.filter(j => j != i and claims.get(j).receipt == r and claims.get(j).st.in(Set("申請中", "否認", "承認"))) == Set()
  // 立替の申請と承認の永続化「操作の競合」：同じ領収書や同じ立替に二つの操作が同時に来たら、一つずつ順に確定する。後のほうは、先のほうの結果を見て、もう一度確かめる。
  // wanted は、依頼した人が望んだ結果がもう成り立っている場面か。already は、もうそうなっていると答えたか。そのときは何も変えない。
  action settle(i: int, who: int, must: bool, may: bool, wanted: bool, already: bool, yes: Claim, no: Claim): bool = {
    val ok = may and not(already)
    val old = claims.get(i)
    val new = if (ok) yes else no
    all {
      claims' = claims.set(i, new),
      lost' = (lost or not(stays(old, new))),
      stranger' = (stranger or not(rightPerson(old, new, who))),
      needless' = (needless or (must and not(ok))),
      careless' = (careless or (ok and not(must))),
      deaf' = (deaf or (wanted and not(already))),
      hasty' = (hasty or (already and not(wanted))),
      blindDenial' = (blindDenial or (new.st == "否認" and old.st != "否認" and old.seen != old.body)),
    }
  }
  action keepChecks = all { lost' = lost, stranger' = stranger, needless' = needless, careless' = careless, blindDenial' = blindDenial, deaf' = deaf, hasty' = hasty }

  action init = all {
    claims' = IDS.mapBy(_ => EMPTY),
    lost' = false, stranger' = false, needless' = false, careless' = false, blindDenial' = false, deaf' = false, hasty' = false,
  }

  // ---- 操作の条件。off に渡した名前の条件だけを、確かめない ----
  // 申請する
  def maySubmit(off: str, i: int, b: int): bool = {
    val c = claims.get(i)
    and {
      // 立替の申請と承認の業務知識「申請の条件」：支払日、支払額、領収書、使い道がそろっている
      // 立替の申請と承認の業務知識「申請の条件」：支払日が、まだ来ていない日ではない
      // 立替の申請と承認の業務知識「申請の条件」：支払額が1円以上である
      off == "submitBadBody" or b != 0,
      // 立替の申請と承認の業務知識「申請の条件」：同じ領収書で、取り消していない立替が無い
      if (off == "submitAsRead") c.sawFree
      else if (off == "ignoreDenied") IDS.forall(j => j == i or not(claims.get(j).st.in(Set("申請中", "承認"))) or claims.get(j).receipt != c.receipt)
      else if (off == "countCancelled") IDS.forall(j => j == i or not(placed(claims.get(j))) or claims.get(j).receipt != c.receipt)
      else noLive(i, c.receipt),
    }
  }
  // 修正する
  def maySave(off: str, i: int, who: int, r: int, b: int): bool = {
    val c = claims.get(i)
    and {
      // 立替の申請と承認の業務知識「修正の条件」：立替を修正できるのは、申請者だけである。
      off == "saveByOther" or who == c.owner,
      // 立替の申請と承認の業務知識「修正の条件」：申請者は「申請中」か「否認」の立替を修正できる。
      off == "saveAsRead" or open(c),
      // 次の文は、修正を断るときを書いている。式は、当てはまらないことを確かめる。
      // 立替の申請と承認の業務知識「修正の条件」：修正後に支払日と支払額、使い道のいずれかが欠けている。または、支払日が未来の日付か、支払額が1円未満である
      off == "saveBadBody" or b != 0,
      // 次の文は、修正を断るときを書いている。式は、当てはまらないことを確かめる。
      // 立替の申請と承認の業務知識「修正の条件」：領収書を、別の領収書に取り替えようとしている
      off == "saveOtherReceipt" or r == c.receipt,
    }
  }
  // 承認する。full は、支払額の全額を承認したか。
  def mayApprove(off: str, i: int, who: int, full: bool): bool = {
    val c = claims.get(i)
    and {
      // 立替の申請と承認の業務知識「承認と否認の条件」：承認と否認ができるのは、事業主だけである。
      off == "approveByOther" or who == BOSS,
      // 立替の申請と承認の業務知識「承認と否認の条件」：立替が「申請中」である
      off == "approveAnyState" or c.st == "申請中",
      // 立替の申請と承認の業務知識「承認と否認の条件」：事業主が立替を見た後に、申請者が立替を修正していない
      off == "approveUnseen" or c.seen == c.body,
      // 立替の申請と承認の業務知識「承認と否認の条件」：承認では、支払額の全額を承認している
      off == "approvePart" or full,
    }
  }
  // 否認する
  def mayDeny(off: str, i: int, who: int, why: int): bool = {
    val c = claims.get(i)
    and {
      // 立替の申請と承認の業務知識「承認と否認の条件」：承認と否認ができるのは、事業主だけである。
      off == "denyByOther" or who == BOSS,
      // 立替の申請と承認の業務知識「承認と否認の条件」：立替が「申請中」である
      off == "denyAnyState" or c.st == "申請中",
      // 立替の申請と承認の業務知識「承認と否認の条件」：事業主が立替を見た後に、申請者が立替を修正していない
      off == "denyUnseen" or c.seen == c.body,
      // 立替の申請と承認の業務知識「承認と否認の条件」：否認では、否認理由を書いている
      off == "denyNoReason" or why != 0,
    }
  }
  // 取り消す
  def mayCancel(off: str, i: int, who: int, why: int): bool = {
    val c = claims.get(i)
    and {
      // 立替の申請と承認の業務知識「取消しの条件」：立替を取り消せるのは、事業主だけである。
      off == "cancelByOther" or who == BOSS,
      // 立替の申請と承認の業務知識「取消しの条件」：事業主は、「承認」の立替を、理由を付けて取り消す。
      off == "cancelAnyState" or c.st == "承認" or (off == "cancelAgain" and c.st == "取消し"),
      // 立替の申請と承認の業務知識「取消しの条件」：事業主は、「承認」の立替を、理由を付けて取り消す。
      off == "cancelNoReason" or why != 0,
    }
  }

  // ---- もうそうなっている、と答える条件。どれも、確定する時点の立替だけで見分ける ----
  // 立替の申請と承認の永続化「再送への応答」：同じ従業員の、同じ領収書、支払日、支払額、使い道の立替があり、取り消していない
  def submitted(off: str, i: int, b: int): bool = off != "refuseAgain" and IDS.exists(j => j != i and live(claims.get(j)) and and {
    claims.get(j).receipt == claims.get(i).receipt,
    off == "sameForAnyone" or claims.get(j).owner == claims.get(i).owner,
    off == "sameForAnyBody" or claims.get(j).body == b,
  })
  // 立替の申請と承認の永続化「再送への応答」：事業主が見た内容で、もう承認している
  // 立替の申請と承認の永続化「再送への応答」：事業主が見た内容を、同じ理由で、もう否認している
  // 立替の申請と承認の永続化「再送への応答」：同じ理由で、もう取り消している
  def answered(off: str, i: int, who: int, st: str, sameContent: bool): bool =
    off != "refuseAgain" and claims.get(i).st == st and who == BOSS and sameContent
  // 立替の申請と承認の永続化「再送への応答」：その立替が、送られた内容のまま、もう承認されている
  def saved(off: str, i: int, who: int, r: int, b: int): bool = {
    val c = claims.get(i)
    off != "refuseAgain" and c.st == "承認" and who == c.owner and r == c.receipt and b == c.body
  }

  // ---- 見る時点と、確定する時点を分ける ----
  action ask(i: int, who: int, r: int): bool = all {
    claims.get(i).st == "立替が無い", who != BOSS,
    claims' = claims.set(i, { ...EMPTY, st: "申請の答えを待つ", owner: who, receipt: r, sawFree: noLive(i, r) }), keepChecks,
  }
  // 立替の申請と承認の業務知識「申請の条件」：一つでも満たさなければ申請を断り、立替を作らない。
  action submit(off: str, i: int, b: int): bool = {
    val c = claims.get(i)
    all { c.st == "申請の答えを待つ", settle(i, c.owner, b.in(Set(1, 2)) and receiptIsFree(i, c.receipt), maySubmit(off, i, b),
      IDS.filter(j => placed(claims.get(j)) and claims.get(j).st != "取消し").map(j => (claims.get(j).owner, claims.get(j).receipt, claims.get(j).body)).contains((c.owner, c.receipt, b)),
      submitted(off, i, b), { ...c, st: "申請中", body: b, sawFree: false }, EMPTY) }
  }
  // 修正できる状態だと読んで、書き始める。書いている間に、答えが出ることがある。
  action write(i: int): bool = {
    val c = claims.get(i)
    all { open(c), not(c.writing), claims' = claims.set(i, { ...c, writing: true }), keepChecks }
  }
  // だれが、どの領収書で、どの内容を送るかは、送る時に決まる。
  action save(off: str, i: int, who: int, r: int, b: int): bool = {
    val c = claims.get(i)
    val done = { ...c, writing: false }
    all {
      c.writing,
      settle(i, who, who == c.owner and r == c.receipt and b.in(Set(1, 2)) and (c.st == "申請中" or c.st == "否認"), maySave(off, i, who, r, b),
        (c.st, c.owner, c.receipt, c.body) == ("承認", who, r, b), saved(off, i, who, r, b),
        { ...done, st: if (open(c)) "申請中" else c.st, receipt: r, body: b, why: 0 }, done),
    }
  }
  action look(i: int): bool = {
    val c = claims.get(i)
    all { placed(c), claims' = claims.set(i, { ...c, seen: c.body }), keepChecks }
  }
  // 承認と否認は、事業主が立替を見た後にだけ送られるとする。見た内容が無ければ、今の内容と比べられないからである。
  action approve(off: str, i: int, who: int, full: bool): bool = {
    val c = claims.get(i)
    all {
      placed(c), c.seen != -1,
      settle(i, who, who == BOSS and full and c.st == "申請中" and c.seen == c.body, mayApprove(off, i, who, full),
        who == BOSS and full and c.st == "承認" and c.okSeen == c.seen, answered(off, i, who, "承認", full and c.seen == c.body), { ...c, st: "承認", okSeen: c.seen, okAll: full }, c),
    }
  }
  action deny(off: str, i: int, who: int, why: int): bool = {
    val c = claims.get(i)
    all { placed(c), c.seen != -1, settle(i, who, who == BOSS and why > 0 and c.st == "申請中" and c.seen == c.body, mayDeny(off, i, who, why),
        who == BOSS and why > 0 and c.st == "否認" and c.why == why and c.seen == c.body, answered(off, i, who, "否認", c.why == why and c.seen == c.body), { ...c, st: "否認", why: why }, c) }
  }
  action cancel(off: str, i: int, who: int, why: int): bool = {
    val c = claims.get(i)
    all { placed(c), settle(i, who, who == BOSS and why > 0 and c.st == "承認", mayCancel(off, i, who, why),
        who == BOSS and why > 0 and (c.st, c.why) == ("取消し", why), answered(off, i, who, "取消し", c.why == why), { ...c, st: "取消し", why: why }, c) }
  }
  action stutter = all { claims' = claims, keepChecks }

  action plan(off: str): bool = {
    nondet i = IDS.oneOf()
    nondet who = PEOPLE.oneOf()
    nondet r = Set(1, 2).oneOf()
    nondet b = Set(0, 1, 2).oneOf()
    nondet full = Set(true, false).oneOf()    // 支払額の全額を承認したか
    nondet why = Set(0, 1, 2).oneOf()         // 書いた理由
    any {
      ask(i, who, r), submit(off, i, b), write(i), save(off, i, who, r, b), look(i),
      approve(off, i, who, full), deny(off, i, who, why), cancel(off, i, who, why), stutter,
    }
  }
  // 今の決まり：どの条件も外さない。
  action step = plan("")

  // 立替の申請と承認の業務知識「常に成り立つ条件」：一回の支払いについて、取り消していない立替は一件までである。
  // 立替の申請と承認の業務知識「領収書一枚に対する立替の件数」：取り消していない立替は、一枚の領収書に一件しか無い。
  val oneLive = IDS.forall(i => live(claims.get(i)) implies noLive(i, claims.get(i).receipt))
  // 立替の申請と承認の業務知識「常に成り立つ条件」：事業主が承認した内容は、事業主が見た内容と同じであり、取り消した後も変わらない。
  val approvedAsSeen = IDS.forall(i => wasApproved(claims.get(i)) implies claims.get(i).body == claims.get(i).okSeen)
  // 立替の申請と承認の業務知識「取消し」：取消しは、事業主が、承認した立替の承認を、理由を付けてやめることである。
  val cancelledWasApproved = IDS.forall(i => claims.get(i).st == "取消し" implies wasApproved(claims.get(i)))
  // 立替の申請と承認の業務知識「申請の条件」：支払日、支払額、領収書、使い道がそろっている
  // 立替の申請と承認の業務知識「申請の条件」：支払日が、まだ来ていない日ではない
  // 立替の申請と承認の業務知識「申請の条件」：支払額が1円以上である
  // 次の文は、修正を断るときを書いている。式は、当てはまらないことを確かめる。
  // 立替の申請と承認の業務知識「修正の条件」：修正後に支払日と支払額、使い道のいずれかが欠けている。または、支払日が未来の日付か、支払額が1円未満である
  val bodyIsValid = IDS.forall(i => placed(claims.get(i)) implies claims.get(i).body != 0)
  // 立替の申請と承認の業務知識「承認と否認の条件」：否認では、否認理由を書いている
  // 立替の申請と承認の業務知識「取消しの条件」：事業主は、「承認」の立替を、理由を付けて取り消す。
  val reasonGiven = IDS.forall(i => claims.get(i).st.in(Set("否認", "取消し")) implies claims.get(i).why != 0)
  // 立替の申請と承認の業務知識「承認と否認」：事業主は、支払額の一部だけを承認できない。
  val approvedInFull = IDS.forall(i => wasApproved(claims.get(i)) implies claims.get(i).okAll)
  // 立替の申請と承認の業務知識「修正の条件」：修正できる項目は支払日と支払額、使い道である。
  // 立替の申請と承認の業務知識「取消し」：事業主が立替を取り消しても、承認した立替の内容と承認日は残る。
  // 立替の申請と承認の業務知識「誤りの訂正方法」：「承認」から「申請中」には戻れず、「取消し」からはどの状態にも変わらない。
  // 立替の申請と承認の永続化「再送への応答」：前にある記録と日時は変えない。
  val recordsStay = not(lost)
  // 立替の申請と承認の業務知識「修正の条件」：立替を修正できるのは、申請者だけである。
  // 立替の申請と承認の業務知識「承認と否認の条件」：承認と否認ができるのは、事業主だけである。
  // 立替の申請と承認の業務知識「取消しの条件」：立替を取り消せるのは、事業主だけである。
  val onlyByRightPerson = not(stranger)
  // 次の四つの文を、二つの性質に分けて調べる。条件がそろえば断らないことと、条件が欠ければ受けないことである。
  // 立替の申請と承認の業務知識「申請の条件」：すべて満たせば申請を受け付け、立替を作る。一つでも満たさなければ申請を断り、立替を作らない。
  // 立替の申請と承認の業務知識「修正の条件」：次のどれかに当てはまれば、プロダクトは修正を断り、立替を元のまま残す。
  // 立替の申請と承認の業務知識「承認と否認の条件」：満たさなければ断り、立替を元のまま残す。
  // 立替の申請と承認の業務知識「取消しの条件」：次のどちらかに当てはまれば、プロダクトは取消しを断り、立替を元のまま残す。
  val refusedOnlyWhenUnmet = not(needless)
  val acceptedOnlyWhenMet = not(careless)
  // 立替の申請と承認の業務知識「承認と否認の条件」：事業主が立替を見た後に、申請者が立替を修正していない
  // 立替の申請と承認の業務知識「承認と否認の条件」：申請者が立替を修正した場合、事業主は修正後の立替の内容を見てから承認か否認をする。
  val deniedAsSeen = not(blindDenial)

  // 立替の申請と承認の永続化「再送への応答」：依頼した人が望んだ結果がもう成り立っていれば、プロダクトは「もうそうなっている」と答える。
  val sameRequestAnswered = not(deaf)
  // 立替の申請と承認の永続化「再送への応答」：一つでも違えば、同じ依頼とはみなさず、いつもの条件で受けるか断る。
  val alreadyOnlyWhenTrue = not(hasty)

  // 否認され、修正し、見直されて、承認される。
  run deniedThenApprovedTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(deny("", 1, BOSS, 1))
    .then(write(1)).then(save("", 1, 1, 1, 2)).then(look(1)).then(approve("", 1, BOSS, true))
    .expect(claims.get(1).st == "承認" and claims.get(1).body == 2)
  // 取り消した後、同じ領収書で新しく申請する。前の立替は残る。
  run cancelledThenNewTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(approve("", 1, BOSS, true))
    .then(cancel("", 1, BOSS, 1)).then(ask(2, 1, 1)).then(submit("", 2, 2))
    .expect(claims.get(1).st == "取消し" and claims.get(1).body == 1 and claims.get(2).st == "申請中")
  // 領収書が違えば、二件とも申請できる。
  run twoReceiptsTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(ask(2, 1, 2)).then(submit("", 2, 1))
    .expect(IDS.forall(i => claims.get(i).st == "申請中"))
  // 二つの申請が、どちらも取り消していない立替は無いと読む。一件だけ成立する。
  run bothAskTest = init.then(ask(1, 1, 1)).then(ask(2, 2, 1)).expect(IDS.forall(i => claims.get(i).sawFree))
    .then(submit("", 1, 1)).then(submit("", 2, 1)).expect(claims.get(1).st == "申請中" and claims.get(2).st == "立替が無い")
  // 書いている間に承認される。承認した内容は変わらない。
  run approvedWhileWritingTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(write(1))
    .then(approve("", 1, BOSS, true)).then(save("", 1, 1, 1, 2)).expect(claims.get(1).st == "承認" and claims.get(1).body == 1)
  // 書いている間に否認される。修正した内容が残り、申請中に戻る。
  run deniedWhileWritingTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(write(1))
    .then(deny("", 1, BOSS, 1)).then(save("", 1, 1, 1, 2)).expect(claims.get(1).st == "申請中" and claims.get(1).body == 2)
  // 事業主が見た後に修正される。そのままでは、承認も否認もできない。
  run editedAfterLookTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(write(1)).then(save("", 1, 1, 1, 2))
    .then(approve("", 1, BOSS, true)).expect(claims.get(1).st == "申請中")
    .then(deny("", 1, BOSS, 1)).expect(claims.get(1).st == "申請中" and refusedOnlyWhenUnmet)
  // 承認した後に、同じ申請と、同じ承認がもう一度届く。
  run sentAgainTest = init.then(ask(1, 1, 1)).then(ask(2, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(approve("", 1, BOSS, true))
    .then(submit("", 2, 1)).then(approve("", 1, BOSS, true)).expect(claims.get(1).st == "承認" and claims.get(2).st == "立替が無い" and sameRequestAnswered)
  // 取り消した後に、別の理由の取消しが届く。前の理由のまま残る。
  run cancelledTwiceTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(approve("", 1, BOSS, true))
    .then(cancel("", 1, BOSS, 1)).then(cancel("", 1, BOSS, 2)).expect(claims.get(1).why == 1)
}
