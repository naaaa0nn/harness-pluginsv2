// 申請、修正、承認、否認、取消しがどの順に重なっても、同じ支払いを二度承認せず、承認した内容が変わらないかを調べる。
// 検証する資料：立替の申請と承認の抽象モデル。注記の I、A、O、P は、その資料の記号である。
// 領収書は二枚、申請は二件まで。従業員は二人（1と2）、事業主は一人（9）。
// 内容は、申請できる条件を満たす二通り（1と2）と、満たさない一通り（0）とする。
module claim_overlap {
  // st は none（無い）、asking（申請の答えを待つ）、pending（申請中）、denied（否認）、approved（承認）、cancelled（取消し）。
  // writing は、修正できる状態だと読んで、修正を書いている間。
  // seen は、事業主が画面で見た内容。まだ見ていなければ -1。sawFree は、申請を始めた時に、取り消していない立替が無いと読んだか。
  // okSeen は、承認した時に事業主が見ていた内容。承認したことが無ければ -1。okAll は、支払額の全部を承認したか。
  // why は、否認理由か取消し理由。二通り（1と2）あり、0 は無いことを表す。
  type Claim = { st: str, owner: int, receipt: int, body: int, sawFree: bool, writing: bool, seen: int, okSeen: int, okAll: bool, why: int }
  pure val IDS: Set[int] = Set(1, 2)
  pure val BOSS: int = 9
  pure val PEOPLE: Set[int] = Set(1, 2, BOSS)
  pure val EMPTY: Claim = { st: "none", owner: 0, receipt: 0, body: 0, sawFree: false, writing: false, seen: -1, okSeen: -1, okAll: true, why: 0 }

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
  pure def placed(c: Claim): bool = not(c.st.in(Set("none", "asking")))      // 立替である
  pure def live(c: Claim): bool = placed(c) and c.st != "cancelled"          // 取り消していない立替
  pure def open(c: Claim): bool = c.st.in(Set("pending", "denied"))
  pure def wasApproved(c: Claim): bool = c.okSeen != -1
  def noLive(i: int, r: int): bool = IDS.forall(j => j == i or not(live(claims.get(j))) or claims.get(j).receipt != r)

  // ---- 操作の前と後の比べ方。操作の条件とは別に書く ----
  pure def stays(a: Claim, b: Claim): bool = placed(a) implies and {
    placed(b), a.owner == b.owner, a.receipt == b.receipt,
    a.st == "approved" implies b.st.in(Set("approved", "cancelled")),
    a.st == "cancelled" implies b == { ...a, writing: b.writing, seen: b.seen },
  }
  pure def rightPerson(a: Claim, b: Claim, who: int): bool = and {
    (placed(a) and a.body != b.body) implies who == a.owner,
    (a.st != b.st and b.st.in(Set("approved", "denied", "cancelled"))) implies who == BOSS,
  }
  // must は、受けるべき場面か。操作の条件（may…）を使わず、状態の名前から書き直す。ok は、実際に受けたか。
  def receiptIsFree(i: int, r: int): bool =
    IDS.filter(j => j != i and claims.get(j).receipt == r and claims.get(j).st.in(Set("pending", "denied", "approved"))) == Set()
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
      blindDenial' = (blindDenial or (new.st == "denied" and old.st != "denied" and old.seen != old.body)),
    }
  }
  action keepChecks = all { lost' = lost, stranger' = stranger, needless' = needless, careless' = careless, blindDenial' = blindDenial, deaf' = deaf, hasty' = hasty }

  action init = all {
    claims' = IDS.mapBy(_ => EMPTY),
    lost' = false, stranger' = false, needless' = false, careless' = false, blindDenial' = false, deaf' = false, hasty' = false,
  }

  // ---- 事前条件。off に渡した名前の条件だけを、確かめない ----
  // O1 申請する
  def maySubmit(off: str, i: int, b: int): bool = {
    val c = claims.get(i)
    and {
      off == "submitBadBody" or b != 0,
      if (off == "submitAsRead") c.sawFree
      else if (off == "ignoreDenied") IDS.forall(j => j == i or not(claims.get(j).st.in(Set("pending", "approved"))) or claims.get(j).receipt != c.receipt)
      else if (off == "countCancelled") IDS.forall(j => j == i or not(placed(claims.get(j))) or claims.get(j).receipt != c.receipt)
      else noLive(i, c.receipt),
    }
  }
  // O2 修正する
  def maySave(off: str, i: int, who: int, r: int, b: int): bool = {
    val c = claims.get(i)
    and {
      off == "saveByOther" or who == c.owner,
      off == "saveAsRead" or open(c),
      off == "saveBadBody" or b != 0,
      off == "saveOtherReceipt" or r == c.receipt,
    }
  }
  // O3 承認する。all は、支払額の全部を承認したか。
  def mayApprove(off: str, i: int, who: int, full: bool): bool = {
    val c = claims.get(i)
    and {
      off == "approveByOther" or who == BOSS,
      off == "approveAnyState" or c.st == "pending",
      off == "approveUnseen" or c.seen == c.body,
      off == "approvePart" or full,
    }
  }
  // O4 否認する
  def mayDeny(off: str, i: int, who: int, why: int): bool = {
    val c = claims.get(i)
    and {
      off == "denyByOther" or who == BOSS,
      off == "denyAnyState" or c.st == "pending",
      off == "denyUnseen" or c.seen == c.body,
      off == "denyNoReason" or why != 0,
    }
  }
  // O5 取り消す
  def mayCancel(off: str, i: int, who: int, why: int): bool = {
    val c = claims.get(i)
    and {
      off == "cancelByOther" or who == BOSS,
      off == "cancelAnyState" or c.st == "approved" or (off == "cancelAgain" and c.st == "cancelled"),
      off == "cancelNoReason" or why != 0,
    }
  }

  // ---- もうそうなっている、と答える条件。どれも、確定する時点の立替だけで見分ける ----
  // 申請者の、同じ領収書で同じ内容の、取り消していない立替がある。
  def submitted(off: str, i: int, b: int): bool = off != "refuseAgain" and IDS.exists(j => j != i and live(claims.get(j)) and and {
    claims.get(j).receipt == claims.get(i).receipt,
    off == "sameForAnyone" or claims.get(j).owner == claims.get(i).owner,
    off == "sameForAnyBody" or claims.get(j).body == b,
  })
  // 承認、否認、取消しが、同じ内容と同じ理由で、もう付いている。修正した内容が、そのまま承認されている。
  def answered(off: str, i: int, who: int, st: str, sameContent: bool): bool =
    off != "refuseAgain" and claims.get(i).st == st and who == BOSS and sameContent
  def saved(off: str, i: int, who: int, r: int, b: int): bool = {
    val c = claims.get(i)
    off != "refuseAgain" and c.st == "approved" and who == c.owner and r == c.receipt and b == c.body
  }

  // ---- 見る時点と、確定する時点を分ける ----
  action ask(i: int, who: int, r: int): bool = all {
    claims.get(i).st == "none", who != BOSS,
    claims' = claims.set(i, { ...EMPTY, st: "asking", owner: who, receipt: r, sawFree: noLive(i, r) }), keepChecks,
  }
  // 断られた申請は、何も残さない。
  action submit(off: str, i: int, b: int): bool = {
    val c = claims.get(i)
    all { c.st == "asking", settle(i, c.owner, b.in(Set(1, 2)) and receiptIsFree(i, c.receipt), maySubmit(off, i, b),
      IDS.filter(j => placed(claims.get(j)) and claims.get(j).st != "cancelled").map(j => (claims.get(j).owner, claims.get(j).receipt, claims.get(j).body)).contains((c.owner, c.receipt, b)),
      submitted(off, i, b), { ...c, st: "pending", body: b, sawFree: false }, EMPTY) }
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
      settle(i, who, who == c.owner and r == c.receipt and b.in(Set(1, 2)) and (c.st == "pending" or c.st == "denied"), maySave(off, i, who, r, b),
        (c.st, c.owner, c.receipt, c.body) == ("approved", who, r, b), saved(off, i, who, r, b),
        { ...done, st: if (open(c)) "pending" else c.st, receipt: r, body: b, why: 0 }, done),
    }
  }
  action look(i: int): bool = {
    val c = claims.get(i)
    all { placed(c), claims' = claims.set(i, { ...c, seen: c.body }), keepChecks }
  }
  // 見たことのある立替にだけ、答えを送れる。
  action approve(off: str, i: int, who: int, full: bool): bool = {
    val c = claims.get(i)
    all {
      placed(c), c.seen != -1,
      settle(i, who, who == BOSS and full and c.st == "pending" and c.seen == c.body, mayApprove(off, i, who, full),
        who == BOSS and full and c.st == "approved" and c.okSeen == c.seen, answered(off, i, who, "approved", full and c.seen == c.body), { ...c, st: "approved", okSeen: c.seen, okAll: full }, c),
    }
  }
  action deny(off: str, i: int, who: int, why: int): bool = {
    val c = claims.get(i)
    all { placed(c), c.seen != -1, settle(i, who, who == BOSS and why > 0 and c.st == "pending" and c.seen == c.body, mayDeny(off, i, who, why),
        who == BOSS and why > 0 and c.st == "denied" and c.why == why and c.seen == c.body, answered(off, i, who, "denied", c.why == why and c.seen == c.body), { ...c, st: "denied", why: why }, c) }
  }
  action cancel(off: str, i: int, who: int, why: int): bool = {
    val c = claims.get(i)
    all { placed(c), settle(i, who, who == BOSS and why > 0 and c.st == "approved", mayCancel(off, i, who, why),
        who == BOSS and why > 0 and (c.st, c.why) == ("cancelled", why), answered(off, i, who, "cancelled", c.why == why), { ...c, st: "cancelled", why: why }, c) }
  }
  action stutter = all { claims' = claims, keepChecks }

  action plan(off: str): bool = {
    nondet i = IDS.oneOf()
    nondet who = PEOPLE.oneOf()
    nondet r = Set(1, 2).oneOf()
    nondet b = Set(0, 1, 2).oneOf()
    nondet full = Set(true, false).oneOf()    // 支払額の全部を承認したか
    nondet why = Set(0, 1, 2).oneOf()         // 書いた理由
    any {
      ask(i, who, r), submit(off, i, b), write(i), save(off, i, who, r, b), look(i),
      approve(off, i, who, full), deny(off, i, who, why), cancel(off, i, who, why), stutter,
    }
  }
  // 今の決まり：どの条件も外さない。
  action step = plan("")

  // I1 一枚の領収書に、取り消していない立替は一件までである。
  val oneLive = IDS.forall(i => live(claims.get(i)) implies noLive(i, claims.get(i).receipt))
  // I2 承認したことのある立替の内容は、承認した時に事業主が見た内容と同じである。取り消した後も同じである。
  val approvedAsSeen = IDS.forall(i => wasApproved(claims.get(i)) implies claims.get(i).body == claims.get(i).okSeen)
  // I3 取り消した立替は、承認したことがある。
  val cancelledWasApproved = IDS.forall(i => claims.get(i).st == "cancelled" implies wasApproved(claims.get(i)))
  // I4 立替の内容は、申請できる条件を満たす。
  val bodyIsValid = IDS.forall(i => placed(claims.get(i)) implies claims.get(i).body != 0)
  // I5 否認と取消しには、理由がある。
  val reasonGiven = IDS.forall(i => claims.get(i).st.in(Set("denied", "cancelled")) implies claims.get(i).why != 0)
  // I6 承認したのは、立替の支払額の全部である。
  val approvedInFull = IDS.forall(i => wasApproved(claims.get(i)) implies claims.get(i).okAll)
  // I7 立替は消えず、申請者、領収書、承認、取消しは書き換わらない。
  val recordsStay = not(lost)
  // I8 内容を変えたのは申請者であり、承認、否認、取消しをしたのは事業主である。
  val onlyByRightPerson = not(stranger)
  // A1 条件がそろえば断らない。A2 条件が欠ければ受けない。A3 事業主が見ていない内容を、否認したことにしない。
  val refusedOnlyWhenUnmet = not(needless)
  val acceptedOnlyWhenMet = not(careless)
  val deniedAsSeen = not(blindDenial)

  // A4 もう望んだ結果になっていれば、断らずにそう答える。なっていなければ、そう答えない。
  val sameRequestAnswered = not(deaf)
  val alreadyOnlyWhenTrue = not(hasty)

  // 否認され、修正し、見直されて、承認される。
  run deniedThenApprovedTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(deny("", 1, BOSS, 1))
    .then(write(1)).then(save("", 1, 1, 1, 2)).then(look(1)).then(approve("", 1, BOSS, true))
    .expect(claims.get(1).st == "approved" and claims.get(1).body == 2)
  // 取り消した後、同じ領収書で新しく申請する。前の立替は残る。
  run cancelledThenNewTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(approve("", 1, BOSS, true))
    .then(cancel("", 1, BOSS, 1)).then(ask(2, 1, 1)).then(submit("", 2, 2))
    .expect(claims.get(1).st == "cancelled" and claims.get(1).body == 1 and claims.get(2).st == "pending")
  // 領収書が違えば、二件とも申請できる。
  run twoReceiptsTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(ask(2, 1, 2)).then(submit("", 2, 1))
    .expect(IDS.forall(i => claims.get(i).st == "pending"))
  // 二つの申請が、どちらも取り消していない立替は無いと読む。一件だけ成立する。
  run bothAskTest = init.then(ask(1, 1, 1)).then(ask(2, 2, 1)).expect(IDS.forall(i => claims.get(i).sawFree))
    .then(submit("", 1, 1)).then(submit("", 2, 1)).expect(claims.get(1).st == "pending" and claims.get(2).st == "none")
  // 書いている間に承認される。承認した内容は変わらない。
  run approvedWhileWritingTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(write(1))
    .then(approve("", 1, BOSS, true)).then(save("", 1, 1, 1, 2)).expect(claims.get(1).st == "approved" and claims.get(1).body == 1)
  // 書いている間に否認される。修正した内容が残り、申請中に戻る。
  run deniedWhileWritingTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(write(1))
    .then(deny("", 1, BOSS, 1)).then(save("", 1, 1, 1, 2)).expect(claims.get(1).st == "pending" and claims.get(1).body == 2)
  // 事業主が見た後に修正される。そのままでは、承認も否認もできない。
  run editedAfterLookTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(write(1)).then(save("", 1, 1, 1, 2))
    .then(approve("", 1, BOSS, true)).expect(claims.get(1).st == "pending")
    .then(deny("", 1, BOSS, 1)).expect(claims.get(1).st == "pending" and refusedOnlyWhenUnmet)
  // 承認した後に、同じ申請と、同じ承認がもう一度届く。
  run sentAgainTest = init.then(ask(1, 1, 1)).then(ask(2, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(approve("", 1, BOSS, true))
    .then(submit("", 2, 1)).then(approve("", 1, BOSS, true)).expect(claims.get(1).st == "approved" and claims.get(2).st == "none" and sameRequestAnswered)
  // 取り消した後に、別の理由の取消しが届く。前の理由のまま残る。
  run cancelledTwiceTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1)).then(approve("", 1, BOSS, true))
    .then(cancel("", 1, BOSS, 1)).then(cancel("", 1, BOSS, 2)).expect(claims.get(1).why == 1)
}
