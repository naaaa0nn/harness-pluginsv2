// 争いの終わり方が重なったとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「争いの終わり方の重なり.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module dispute_endings_before {
  // 二人への請求。どちらも、同じ一つの傷を直す費用14を求めている。
  pure val CLAIMS = Set("深町", "柏木")
  pure val COST = 14
  pure val WAYS = Set("認める", "運営が決める", "期限が来る", "取り下げる")
  type Seen = { open: bool, others: int, claim: int }

  var clock: int                      // 0：証拠の期限の前、1：証拠の期限の後、2：決める期限の後
  var result: str -> str              // "none" は、まだ終わっていない
  var awarded: str -> int             // 貸す人に渡すと決まった額
  var byGuest: str -> int             // そのうち、借りる人が負う額。残りは運営が負う
  var claimed: str -> int             // 貸す人が求めた額。証拠の期限まで直せる
  var unseen: bool                    // 見た額と違う額で、認めたことにした（検査のためだけに持つ）
  var seen: (str, str) -> Seen        // 請求と終わり方ごとの処理が読んだ値。open が偽なら、読んでいない
  var told: str -> List[int]          // 当事者に伝えた額（検査のためだけに持つ）
  var early: bool                     // 証拠の期限の前に、運営が決めた（検査のためだけに持つ）
  var late: bool                      // 決める期限の後に、期限の到来のほかの終わり方で終えた（検査のためだけに持つ）
  var lateAmend: bool                 // 証拠の期限の後に、求めた額を直した（検査のためだけに持つ）

  pure val JOBS = tuples(CLAIMS, WAYS)
  pure def otherAwards(aw: str -> int, c: str): int = CLAIMS.exclude(Set(c)).fold(0, (acc, x) => acc + aw.get(x))

  action init = all {
    clock' = 0, result' = CLAIMS.mapBy(c => "none"), awarded' = CLAIMS.mapBy(c => 0), byGuest' = CLAIMS.mapBy(c => 0), claimed' = CLAIMS.mapBy(c => COST), unseen' = false,
    seen' = JOBS.mapBy(j => { open: false, others: 0, claim: 0 }), told' = CLAIMS.mapBy(c => []), early' = false, late' = false, lateAmend' = false,
  }
  action tick = all { clock < 2, clock' = clock + 1, result' = result, awarded' = awarded, byGuest' = byGuest, claimed' = claimed, unseen' = unseen, seen' = seen, told' = told, early' = early, late' = late, lateAmend' = lateAmend }
  // 見積書に合わせて、求めた額を直す。
  action amend(c: str, v: int, last: int): bool = all {
    result.get(c) == "none", clock <= last, clock < 2, claimed.get(c) != v, claimed' = claimed.set(c, v),
    clock' = clock, result' = result, awarded' = awarded, byGuest' = byGuest, unseen' = unseen, seen' = seen, told' = told, early' = early, late' = late, lateAmend' = (lateAmend or clock > 0),
  }
  action read(c: str, w: str, waits: bool): bool = all {
    result.get(c) == "none", not(seen.get((c, w)).open),
    if (w == "運営が決める") (waits implies clock == 1) and clock < 2 else if (w == "期限が来る") clock == 2 else true,
    seen' = seen.set((c, w), { open: true, others: otherAwards(awarded, c), claim: claimed.get(c) }),
    clock' = clock, result' = result, awarded' = awarded, byGuest' = byGuest, claimed' = claimed, unseen' = unseen, told' = told, early' = early, late' = late, lateAmend' = lateAmend,
  }
  // recheck なら、まだ終わっていないことを、確定の時点でも確かめる。
  // whole なら、同じ傷に認めた額を、確定の時点で、ほかの請求も含めて数え直す。
  // same なら、認める人が見た額が、いまの求めた額と同じであることを、確定の時点で確かめる。
  // inTime なら、決める期限を過ぎていないことを、確定の時点でも確かめる。期限の到来だけは、期限の後に確定する。
  // pays なら、決める期限が来たときに、残りの全部を運営が負う。
  action commit(c: str, w: str, recheck: bool, whole: bool, pays: bool, same: bool, inTime: bool): bool = {
    val s = seen.get((c, w))
    val rest = COST - (if (whole) otherAwards(awarded, c) else s.others)
    val left = if (claimed.get(c) < rest) claimed.get(c) else rest
    val amount = if (w == "認める" or w == "運営が決める" or (w == "期限が来る" and pays)) left else 0
    val changed = w == "認める" and s.claim != claimed.get(c)
    val allowed = (recheck implies result.get(c) == "none") and (same implies not(changed)) and (inTime implies clock < 2 or w == "期限が来る")
    all {
      s.open, seen' = seen.set((c, w), { open: false, others: 0, claim: 0 }), clock' = clock,
      result' = if (allowed) result.set(c, w) else result,
      awarded' = if (allowed) awarded.set(c, amount) else awarded,
      byGuest' = if (allowed) byGuest.set(c, if (w == "期限が来る") 0 else amount) else byGuest,
      claimed' = claimed, unseen' = (unseen or (allowed and changed)),
      told' = if (allowed) told.set(c, told.get(c).append(amount)) else told,
      early' = (early or (allowed and w == "運営が決める" and clock == 0)), lateAmend' = lateAmend,
      late' = (late or (allowed and w != "期限が来る" and clock == 2)),
    }
  }
  action stutter = all { clock' = clock, result' = result, awarded' = awarded, byGuest' = byGuest, claimed' = claimed, unseen' = unseen, seen' = seen, told' = told, early' = early, late' = late, lateAmend' = lateAmend }
  action stepWith(waits: bool, recheck: bool, whole: bool, pays: bool, same: bool, inTime: bool, amendUntil: int): bool = {
    nondet c = CLAIMS.oneOf()
    nondet w = WAYS.oneOf()
    nondet v = Set(10, COST).oneOf()
    any { tick, amend(c, v, amendUntil), read(c, w, waits), commit(c, w, recheck, whole, pays, same, inTime), stutter }
  }

  // 一つの争いで、当事者に額を伝えるのは一度だけである。
  val toldOnce = CLAIMS.forall(c => told.get(c).length() <= 1)
  // 一つの傷に認めた額の合計は、直す費用を超えない。
  val withinCost = CLAIMS.fold(0, (acc, c) => acc + awarded.get(c)) <= COST
  // 決める期限が来た争いでは、借りる人は負わず、求めた額が貸す人に渡る。同じ傷に認めた額との合計は、直す費用までとする。
  val lateOnOperator = CLAIMS.forall(c => result.get(c) == "期限が来る" implies
    byGuest.get(c) == 0 and (awarded.get(c) == claimed.get(c) or CLAIMS.fold(0, (acc, x) => acc + awarded.get(x)) == COST))
  // 認める人は、見た額でだけ認めたことになる。
  val admittedAsShown = not(unseen)
  // 運営は、証拠の期限が過ぎる前に決めない。
  val neverEarly = not(early)
  // 決める期限を過ぎた争いは、運営が負うほかの終わり方をしない。
  val endedInTime = not(late)
  // 証拠の期限を過ぎたら、求めた額は変わらない。
  val amendedInTime = not(lateAmend)

  action step = stepAsAgreed
  action stepAsAgreed = stepWith(true, true, true, true, true, true, 0)

  // まだ終わっていないと読んだまま確定する。
  action stepNoRecheck = stepWith(true, false, true, true, true, true, 0)
  // 同じ傷に認めた額を、読んだ値のまま使う。
  action stepOwnOnly = stepWith(true, true, false, true, true, true, 0)
  // 証拠の期限を待たずに、運営が決める。
  action stepNoWait = stepWith(false, true, true, true, true, true, 0)
  // 決める期限が来たら、示されなかったとして0円にする。
  action stepLateZero = stepWith(true, true, true, false, true, true, 0)
  // 認める人が見た額と、いまの額を比べない。
  action stepUnseen = stepWith(true, true, true, true, false, true, 0)
  // 期限の到来をまだ記録していなければ、決める期限の後でも、ほかの終わり方を受け付ける。
  action stepLateDecision = stepWith(true, true, true, true, true, false, 0)
  // 証拠の期限の後でも、求めた額を直せる。
  action stepAmendLate = stepWith(true, true, true, true, true, true, 1)
}
