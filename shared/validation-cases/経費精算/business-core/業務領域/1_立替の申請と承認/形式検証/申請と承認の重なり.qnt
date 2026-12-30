// 申請、修正、承認、否認、取消しがどの順に重なっても、同じ支払いを二度承認せず、承認した内容が変わらないかを調べる。
// 検証する資料：立替の申請と承認の業務知識、立替の申請と承認の永続化。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 領収書は二枚（1と2）、申請は二件まで。領収書の 0 は、付けていないことを表す。従業員は二人（1と2）、事業主は一人（9）。
// 内容は、申請できる条件を満たす二通り（1と2）と、満たさない一通り（0）とする。
module claim_overlap {
  // st は、「申請中」「否認」「承認」「取消し」のどれかである。申請する前は「立替が無い」、申請を送ってから答えが決まるまでは「申請の答えを待つ」とする。
  // rev は、修正した回数。looks は、事業主が開いた画面のすべて。前に開いた画面から送ったものも、後から届く。
  // sawFree は、申請を始めた時に、取り消していない立替が無いと読んだか。
  // okSeen は、承認した時に事業主が見ていた内容。承認したことが無ければ -1。okAll は、支払額の全額を承認したか。
  // why は、否認理由か取消し理由。二通り（1と2）あり、0 は無いことを表す。
  type Claim = { st: str, owner: int, receipt: int, body: int, rev: int, sawFree: bool, looks: Set[Look], okSeen: int, okAll: bool, why: int }
  // body と rev は、画面を開いた時の内容と、修正した回数。
  // stale は、開いた後に修正されたか。検査のためだけに持ち、操作の条件では読まない。
  type Look = { body: int, rev: int, stale: bool }
  pure val IDS: Set[int] = Set(1, 2)
  pure val BOSS: int = 9
  pure val PEOPLE: Set[int] = Set(1, 2, BOSS)
  // 試す範囲の上限で、業務の決まりではない。内容を変えて元に戻すには、二回の修正が要る。
  pure val MAX_REV: int = 2
  pure val EMPTY: Claim = { st: "立替が無い", owner: 0, receipt: 0, body: 0, rev: 0, sawFree: false, looks: Set(), okSeen: -1, okAll: true, why: 0 }
  pure val NO_LOOK: Look = { body: -1, rev: -1, stale: false }     // 画面で見た内容を使わない操作

  var claims: int -> Claim
  // ここから下は、検査のためだけに持つ。
  var lost: bool          // 立替が消えたか、申請者、領収書、承認、取消しが書き換わったことがある
  var stranger: bool      // してよい人でない人が、立替を変えたことがある
  var needless: bool      // 条件がそろっているのに断ったことがある
  var careless: bool      // 条件が欠けているのに受けたことがある
  var blind: bool   // 事業主が見た後に修正された立替を、見直さずに承認か否認したことがある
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
    a.st == "取消し" implies b == { ...a, looks: b.looks },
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
  action settle(i: int, who: int, v: Look, must: bool, may: bool, wanted: bool, already: bool, yes: Claim, no: Claim): bool = {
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
      blind' = (blind or (new.st != old.st and new.st.in(Set("承認", "否認")) and v.stale)),
    }
  }
  action keepChecks = all { lost' = lost, stranger' = stranger, needless' = needless, careless' = careless, blind' = blind, deaf' = deaf, hasty' = hasty }

  action init = all {
    claims' = IDS.mapBy(_ => EMPTY),
    lost' = false, stranger' = false, needless' = false, careless' = false, blind' = false, deaf' = false, hasty' = false,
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
      off == "submitNoReceipt" or c.receipt != 0,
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
  def mayApprove(off: str, i: int, who: int, v: Look, full: bool): bool = {
    val c = claims.get(i)
    and {
      // 立替の申請と承認の業務知識「承認と否認の条件」：承認と否認ができるのは、事業主だけである。
      off == "approveByOther" or who == BOSS,
      // 立替の申請と承認の業務知識「承認と否認の条件」：立替が「申請中」である
      off == "approveAnyState" or c.st == "申請中",
      // 立替の申請と承認の業務知識「承認と否認の条件」：事業主が立替を見た後に、申請者が立替を修正していない
      // 立替の申請と承認の永続化「満たすべき条件」：修正した回数が、事業主が見た時と同じである。
      if (off == "approveUnseen") true else if (off == "approveByBody") v.body == c.body else v.rev == c.rev,
      // 立替の申請と承認の業務知識「承認と否認の条件」：承認では、支払額の全額を承認している
      off == "approvePart" or full,
    }
  }
  // 否認する
  def mayDeny(off: str, i: int, who: int, v: Look, why: int): bool = {
    val c = claims.get(i)
    and {
      // 立替の申請と承認の業務知識「承認と否認の条件」：承認と否認ができるのは、事業主だけである。
      off == "denyByOther" or who == BOSS,
      // 立替の申請と承認の業務知識「承認と否認の条件」：立替が「申請中」である
      off == "denyAnyState" or c.st == "申請中",
      // 立替の申請と承認の業務知識「承認と否認の条件」：事業主が立替を見た後に、申請者が立替を修正していない
      // 立替の申請と承認の永続化「満たすべき条件」：修正した回数が、事業主が見た時と同じである。
      if (off == "denyUnseen") true else if (off == "denyByBody") v.body == c.body else v.rev == c.rev,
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
  // 立替の申請と承認の永続化「再送への応答」：事業主が見た後に修正されておらず、もう承認している
  // 立替の申請と承認の永続化「再送への応答」：事業主が見た後に修正されておらず、同じ理由で、もう否認している
  // 立替の申請と承認の永続化「再送への応答」：同じ理由で、もう取り消している
  def answered(off: str, i: int, who: int, st: str, same: bool): bool =
    off != "refuseAgain" and claims.get(i).st == st and who == BOSS and same
  def unedited(off: str, i: int, v: Look): bool = off == "sameForAnyLook" or v.rev == claims.get(i).rev
  // 立替の申請と承認の永続化「再送への応答」：その立替が、送られた内容のまま、「申請中」か「承認」である
  def saved(off: str, i: int, who: int, r: int, b: int): bool = {
    val c = claims.get(i)
    off != "refuseAgain" and (c.st == "承認" or (c.st == "申請中" and off != "sameSaveCounts")) and who == c.owner and r == c.receipt and b == c.body
  }

  // ---- 見る時点と、確定する時点を分ける ----
  action ask(i: int, who: int, r: int): bool = all {
    claims.get(i).st == "立替が無い", who != BOSS,
    claims' = claims.set(i, { ...EMPTY, st: "申請の答えを待つ", owner: who, receipt: r, sawFree: noLive(i, r) }), keepChecks,
  }
  // 立替の申請と承認の業務知識「申請の条件」：一つでも満たさなければ申請を断り、立替を作らない。
  action submit(off: str, i: int, b: int): bool = {
    val c = claims.get(i)
    all { c.st == "申請の答えを待つ", settle(i, c.owner, NO_LOOK, b.in(Set(1, 2)) and c.receipt.in(Set(1, 2)) and receiptIsFree(i, c.receipt), maySubmit(off, i, b),
      IDS.filter(j => placed(claims.get(j)) and claims.get(j).st != "取消し").map(j => (claims.get(j).owner, claims.get(j).receipt, claims.get(j).body)).contains((c.owner, c.receipt, b)),
      submitted(off, i, b), { ...c, st: "申請中", body: b, sawFree: false }, EMPTY) }
  }
  // だれが、どの領収書で、どの内容を送るかは、送る時に決まる。立替は「申請中」から始まるので、修正を書き始めた時には、いつも修正できた。
  // だから、書いている間に答えが出た修正も、応答を失って送り直した修正も、いつ届いてもよいものとして表す。
  action save(off: str, i: int, who: int, r: int, b: int): bool = {
    val c = claims.get(i)
    val done = { ...c, st: if (open(c)) "申請中" else c.st, receipt: r, body: b, why: if (open(c)) 0 else c.why,
      // 立替の申請と承認の永続化「記録する事実と時点」：修正を受け付けるたびに、修正した回数を一つ増やす。
      rev: if (off == "noCount") c.rev else c.rev + 1, looks: c.looks.map(v => { ...v, stale: true }) }
    val mine = who == c.owner and r == c.receipt
    all {
      placed(c),
      c.rev < MAX_REV or not(maySave(off, i, who, r, b)) or saved(off, i, who, r, b),
      settle(i, who, NO_LOOK, mine and b.in(Set(1, 2)) and (c.st == "否認" or (c.st == "申請中" and b != c.body)), maySave(off, i, who, r, b),
        mine and b == c.body and Set("申請中", "承認").contains(c.st), saved(off, i, who, r, b), done, c),
    }
  }
  action look(i: int): bool = {
    val c = claims.get(i)
    all { placed(c), claims' = claims.set(i, { ...c, looks: c.looks.union(Set({ body: c.body, rev: c.rev, stale: false })) }), keepChecks }
  }
  // 承認と否認は、事業主が立替を見た後にだけ送られるとする。見た時の修正した回数が無ければ、今の回数と比べられないからである。
  // v は、送った画面で見ていたもの。最後に開いた画面とは限らない。
  action approve(off: str, i: int, who: int, v: Look, full: bool): bool = {
    val c = claims.get(i)
    settle(i, who, v, who == BOSS and full and c.st == "申請中" and not(v.stale), mayApprove(off, i, who, v, full),
      who == BOSS and full and c.st == "承認" and not(v.stale), answered(off, i, who, "承認", full and unedited(off, i, v)),
      { ...c, st: "承認", okSeen: v.body, okAll: full }, c)
  }
  action deny(off: str, i: int, who: int, v: Look, why: int): bool = {
    val c = claims.get(i)
    settle(i, who, v, who == BOSS and why > 0 and c.st == "申請中" and not(v.stale), mayDeny(off, i, who, v, why),
      who == BOSS and why > 0 and c.st == "否認" and c.why == why and not(v.stale), answered(off, i, who, "否認", c.why == why and unedited(off, i, v)),
      { ...c, st: "否認", why: why }, c)
  }
  action cancel(off: str, i: int, who: int, why: int): bool = {
    val c = claims.get(i)
    all { placed(c), settle(i, who, NO_LOOK, who == BOSS and why > 0 and c.st == "承認", mayCancel(off, i, who, why),
        who == BOSS and why > 0 and (c.st, c.why) == ("取消し", why), answered(off, i, who, "取消し", c.why == why), { ...c, st: "取消し", why: why }, c) }
  }
  action stutter = all { claims' = claims, keepChecks }

  action plan(off: str): bool = {
    nondet i = IDS.oneOf()
    any {
      { nondet who = PEOPLE.oneOf()
        nondet r = Set(0, 1, 2).oneOf()
        ask(i, who, r) },
      { nondet b = Set(0, 1, 2).oneOf()
        submit(off, i, b) },
      { nondet who = PEOPLE.oneOf()
        nondet r = Set(1, 2).oneOf()
        nondet b = Set(0, 1, 2).oneOf()
        save(off, i, who, r, b) },
      look(i),
      { nondet who = PEOPLE.oneOf()
        nondet v = claims.get(i).looks.oneOf()
        nondet full = Set(true, false).oneOf()    // 支払額の全額を承認したか
        approve(off, i, who, v, full) },
      { nondet who = PEOPLE.oneOf()
        nondet v = claims.get(i).looks.oneOf()
        nondet why = Set(0, 1, 2).oneOf()         // 書いた理由
        deny(off, i, who, v, why) },
      { nondet who = PEOPLE.oneOf()
        nondet why = Set(0, 1, 2).oneOf()
        cancel(off, i, who, why) },
      stutter,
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
  // 立替の申請と承認の業務知識「申請の条件」：支払日、支払額、領収書、使い道がそろっている
  val receiptGiven = IDS.forall(i => placed(claims.get(i)) implies claims.get(i).receipt != 0)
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
  val decidedAsSeen = not(blind)
  // 立替の申請と承認の永続化「記録する事実と時点」：内容が元に戻っていても、見た時と今の回数が違えば、修正されたと分かる。
  val revisionTells = IDS.forall(i => claims.get(i).looks.forall(v => v.stale iff v.rev != claims.get(i).rev))

  // 立替の申請と承認の永続化「再送への応答」：依頼した人が望んだ結果がもう成り立っていれば、プロダクトは「もうそうなっている」と答える。
  val sameRequestAnswered = not(deaf)
  // 立替の申請と承認の永続化「再送への応答」：一つでも違えば、同じ依頼とはみなさず、いつもの条件で受けるか断る。
  val alreadyOnlyWhenTrue = not(hasty)

  // 事業主が、最後に開いた画面から送る。
  pure def at(b: int, n: int): Look = { body: b, rev: n, stale: false }
  pure def old(b: int, n: int): Look = { body: b, rev: n, stale: true }
  run start = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(look(1))

  // 否認され、修正し、見直されて、承認される。
  run deniedThenApprovedTest = start.then(deny("", 1, BOSS, at(1, 0), 1))
    .then(save("", 1, 1, 1, 2)).then(look(1)).then(approve("", 1, BOSS, at(2, 1), true))
    .expect(claims.get(1).st == "承認" and claims.get(1).body == 2)
  // 取り消した後、同じ領収書で新しく申請する。前の立替は残る。
  run cancelledThenNewTest = start.then(approve("", 1, BOSS, at(1, 0), true))
    .then(cancel("", 1, BOSS, 1)).then(ask(2, 1, 1)).then(submit("", 2, 2))
    .expect(claims.get(1).st == "取消し" and claims.get(1).body == 1 and claims.get(2).st == "申請中")
  // 領収書が違えば、二件とも申請できる。
  run twoReceiptsTest = init.then(ask(1, 1, 1)).then(submit("", 1, 1)).then(ask(2, 1, 2)).then(submit("", 2, 1))
    .expect(IDS.forall(i => claims.get(i).st == "申請中"))
  // 領収書を付けずに申請する。立替はできない。
  run noReceiptTest = init.then(ask(1, 1, 0)).then(submit("", 1, 1)).expect(claims.get(1).st == "立替が無い")
  // 二つの申請が、どちらも取り消していない立替は無いと読む。一件だけ成立する。
  run bothAskTest = init.then(ask(1, 1, 1)).then(ask(2, 2, 1)).expect(IDS.forall(i => claims.get(i).sawFree))
    .then(submit("", 1, 1)).then(submit("", 2, 1)).expect(claims.get(1).st == "申請中" and claims.get(2).st == "立替が無い")
  // 書いている間に承認される。承認した内容は変わらない。
  run approvedWhileWritingTest = start.then(approve("", 1, BOSS, at(1, 0), true)).then(save("", 1, 1, 1, 2))
    .expect(claims.get(1).st == "承認" and claims.get(1).body == 1)
  // 書いている間に否認される。修正した内容が残り、申請中に戻る。
  run deniedWhileWritingTest = start.then(deny("", 1, BOSS, at(1, 0), 1)).then(save("", 1, 1, 1, 2))
    .expect(claims.get(1).st == "申請中" and claims.get(1).body == 2)
  // 事業主が見た後に修正される。そのままでは、承認も否認もできない。
  run editedAfterLookTest = start.then(save("", 1, 1, 1, 2))
    .then(approve("", 1, BOSS, old(1, 0), true)).expect(claims.get(1).st == "申請中")
    .then(deny("", 1, BOSS, old(1, 0), 1)).expect(claims.get(1).st == "申請中" and refusedOnlyWhenUnmet)
  // 事業主が見た後に修正され、もう一度修正されて、見た時の内容に戻る。見直すまでは、承認も否認もできない。
  run editedBackTest = start.then(save("", 1, 1, 1, 2)).then(save("", 1, 1, 1, 1))
    .then(approve("", 1, BOSS, old(1, 0), true)).then(deny("", 1, BOSS, old(1, 0), 1)).expect(claims.get(1).st == "申請中" and claims.get(1).body == 1)
    .then(look(1)).then(approve("", 1, BOSS, at(1, 2), true)).expect(claims.get(1).st == "承認")
  // 否認した後に同じ内容で出し直され、前の否認がもう一度届く。見直していないので断る。
  run denialSentAgainTest = start.then(deny("", 1, BOSS, at(1, 0), 1)).then(save("", 1, 1, 1, 1)).then(deny("", 1, BOSS, old(1, 0), 1))
    .expect(claims.get(1).st == "申請中")
  // 承認した後に、同じ申請と、同じ承認がもう一度届く。
  run sentAgainTest = start.then(ask(2, 1, 1)).then(approve("", 1, BOSS, at(1, 0), true))
    .then(submit("", 2, 1)).then(approve("", 1, BOSS, at(1, 0), true)).expect(claims.get(1).st == "承認" and claims.get(2).st == "立替が無い" and sameRequestAnswered)
  // 修正の応答を失い、承認の前と後に、同じ修正を送り直す。修正した回数は増えず、承認も妨げない。
  run savedAgainTest = start.then(save("", 1, 1, 1, 2)).then(look(1)).then(save("", 1, 1, 1, 2)).then(approve("", 1, BOSS, at(2, 1), true))
    .then(save("", 1, 1, 1, 2)).expect(claims.get(1).st == "承認" and claims.get(1).rev == 1 and sameRequestAnswered)
  // 取り消した後に、別の理由の取消しが届く。前の理由のまま残る。
  run cancelledTwiceTest = start.then(approve("", 1, BOSS, at(1, 0), true))
    .then(cancel("", 1, BOSS, 1)).then(cancel("", 1, BOSS, 2)).expect(claims.get(1).why == 1)
}
