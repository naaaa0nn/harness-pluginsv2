// 認める、運営が決める、期限が来る、取り下げるが重なり、同じ傷を二人に請求していても、答えが一度だけ決まり、直す費用を超えないか（直す前）。
// 条件を一つずつ外した形で、違反が出ることを示す。確かめる決まりは「争いの終わり方の重なり.qnt」と同じである。
//
//   quint verify "争いの終わり方の重なり_直す前.qnt" --backend=tlc --step <形> --invariant <性質>
//     stepNoRecheck   まだ終わっていないと読んだまま確定する     → toldOnce に違反
//     stepOwnOnly     同じ傷に認めた額を、読んだ値のまま使う     → withinCost に違反
//     stepNoWait      証拠の期限を待たずに決める                 → neverEarly に違反
//     stepLateZero    決める期限が来たら、示されなかったとして0円にする → lateOnOperator に違反
//     stepUnseen      見た額と比べずに、認めたことにする         → admittedAsShown に違反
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

  pure val JOBS = tuples(CLAIMS, WAYS)
  pure def otherAwards(aw: str -> int, c: str): int = CLAIMS.exclude(Set(c)).fold(0, (acc, x) => acc + aw.get(x))

  action init = all {
    clock' = 0, result' = CLAIMS.mapBy(c => "none"), awarded' = CLAIMS.mapBy(c => 0), byGuest' = CLAIMS.mapBy(c => 0), claimed' = CLAIMS.mapBy(c => COST), unseen' = false,
    seen' = JOBS.mapBy(j => { open: false, others: 0, claim: 0 }), told' = CLAIMS.mapBy(c => []), early' = false,
  }
  action tick = all { clock < 2, clock' = clock + 1, result' = result, awarded' = awarded, byGuest' = byGuest, claimed' = claimed, unseen' = unseen, seen' = seen, told' = told, early' = early }
  // 見積書に合わせて、求めた額を直す。
  action amend(c: str, v: int): bool = all {
    result.get(c) == "none", clock == 0, claimed.get(c) != v, claimed' = claimed.set(c, v),
    clock' = clock, result' = result, awarded' = awarded, byGuest' = byGuest, unseen' = unseen, seen' = seen, told' = told, early' = early,
  }
  action read(c: str, w: str, waits: bool): bool = all {
    result.get(c) == "none", not(seen.get((c, w)).open),
    if (w == "運営が決める") (waits implies clock == 1) and clock < 2 else if (w == "期限が来る") clock == 2 else true,
    seen' = seen.set((c, w), { open: true, others: otherAwards(awarded, c), claim: claimed.get(c) }),
    clock' = clock, result' = result, awarded' = awarded, byGuest' = byGuest, claimed' = claimed, unseen' = unseen, told' = told, early' = early,
  }
  // recheck なら、まだ終わっていないことを、確定の時点でも確かめる。
  // whole なら、同じ傷に認めた額を、確定の時点で、ほかの請求も含めて数え直す。
  // same なら、認める人が見た額が、いまの求めた額と同じであることを、確定の時点で確かめる。
  // pays なら、決める期限が来たときに、残りの全部を運営が負う。
  action commit(c: str, w: str, recheck: bool, whole: bool, pays: bool, same: bool): bool = {
    val s = seen.get((c, w))
    val rest = COST - (if (whole) otherAwards(awarded, c) else s.others)
    val left = if (claimed.get(c) < rest) claimed.get(c) else rest
    val amount = if (w == "認める" or w == "運営が決める" or (w == "期限が来る" and pays)) left else 0
    val changed = w == "認める" and s.claim != claimed.get(c)
    val allowed = (recheck implies result.get(c) == "none") and (same implies not(changed))
    all {
      s.open, seen' = seen.set((c, w), { open: false, others: 0, claim: 0 }), clock' = clock,
      result' = if (allowed) result.set(c, w) else result,
      awarded' = if (allowed) awarded.set(c, amount) else awarded,
      byGuest' = if (allowed) byGuest.set(c, if (w == "期限が来る") 0 else amount) else byGuest,
      claimed' = claimed, unseen' = (unseen or (allowed and changed)),
      told' = if (allowed) told.set(c, told.get(c).append(amount)) else told,
      early' = (early or (allowed and w == "運営が決める" and clock == 0)),
    }
  }
  action stutter = all { clock' = clock, result' = result, awarded' = awarded, byGuest' = byGuest, claimed' = claimed, unseen' = unseen, seen' = seen, told' = told, early' = early }
  action stepWith(waits: bool, recheck: bool, whole: bool, pays: bool, same: bool): bool = {
    nondet c = CLAIMS.oneOf()
    nondet w = WAYS.oneOf()
    nondet v = Set(10, COST).oneOf()
    any { tick, amend(c, v), read(c, w, waits), commit(c, w, recheck, whole, pays, same), stutter }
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

  action stepNoRecheck = stepWith(true, false, true, true, true)
  action stepOwnOnly = stepWith(true, true, false, true, true)
  action stepNoWait = stepWith(false, true, true, true, true)
  action stepLateZero = stepWith(true, true, true, false, true)
  action stepUnseen = stepWith(true, true, true, true, false)
  action step = stepNoRecheck
}
