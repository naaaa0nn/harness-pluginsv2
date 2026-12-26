// 認める、運営が決める、期限が来る、取り下げるが重なり、同じ傷を二人に請求していても、答えが一度だけ決まり、直す費用を超えないか（直した後）。
// 確かめる決まりと、性質の名前：
//   言い分の食い違いの業務知識「状態不変条件3」、返金と請求の永続化 BDD-REFUND-AND-CHARGE-054   toldOnce
//   言い分の食い違いの業務知識「状態不変条件2」、返金と請求の永続化 BDD-REFUND-AND-CHARGE-055       withinCost
//   言い分の食い違いの業務知識「遷移制約」、BDD-REFUND-AND-CHARGE-033                                 neverEarly
//
// どの処理も、読む一歩と、確定する一歩に分けた。間に、ほかの処理が先に確定できる。
// 捨てたもの：証拠の中身、項目、部屋の返金。認める額は、求めた額の全部か、残りの全部とした。
//
//   quint verify "争いの終わり方の重なり.qnt" --backend=tlc --invariants toldOnce withinCost neverEarly → 違反なし
//   quint test "争いの終わり方の重なり.qnt" → 重なりが起きる例
module dispute_endings {
  // 二人への請求。どちらも、同じ一つの傷を直す費用14を求めている。
  pure val CLAIMS = Set("深町", "柏木")
  pure val COST = 14
  pure val WAYS = Set("認める", "運営が決める", "期限が来る", "取り下げる")
  type Seen = { open: bool, others: int }

  var clock: int                      // 0：証拠の期限の前、1：証拠の期限の後、2：決める期限の後
  var result: str -> str              // "none" は、まだ終わっていない
  var awarded: str -> int
  var seen: (str, str) -> Seen        // 請求と終わり方ごとの処理が読んだ値。open が偽なら、読んでいない
  var told: str -> List[int]          // 当事者に伝えた額（検査のためだけに持つ）
  var early: bool                     // 証拠の期限の前に、運営が決めた（検査のためだけに持つ）

  pure val JOBS = tuples(CLAIMS, WAYS)
  pure def otherAwards(aw: str -> int, c: str): int = CLAIMS.exclude(Set(c)).fold(0, (acc, x) => acc + aw.get(x))

  action init = all {
    clock' = 0, result' = CLAIMS.mapBy(c => "none"), awarded' = CLAIMS.mapBy(c => 0),
    seen' = JOBS.mapBy(j => { open: false, others: 0 }), told' = CLAIMS.mapBy(c => []), early' = false,
  }
  action tick = all { clock < 2, clock' = clock + 1, result' = result, awarded' = awarded, seen' = seen, told' = told, early' = early }
  action read(c: str, w: str, waits: bool): bool = all {
    result.get(c) == "none", not(seen.get((c, w)).open),
    if (w == "運営が決める") (waits implies clock == 1) and clock < 2 else if (w == "期限が来る") clock == 2 else true,
    seen' = seen.set((c, w), { open: true, others: otherAwards(awarded, c) }),
    clock' = clock, result' = result, awarded' = awarded, told' = told, early' = early,
  }
  // recheck なら、まだ終わっていないことを、確定の時点でも確かめる。
  // whole なら、同じ傷に認めた額を、確定の時点で、ほかの請求も含めて数え直す。
  action commit(c: str, w: str, recheck: bool, whole: bool): bool = {
    val s = seen.get((c, w))
    val left = COST - (if (whole) otherAwards(awarded, c) else s.others)
    val amount = if (w == "認める" or w == "運営が決める") left else 0
    val allowed = recheck implies result.get(c) == "none"
    all {
      s.open, seen' = seen.set((c, w), { open: false, others: 0 }), clock' = clock,
      result' = if (allowed) result.set(c, w) else result,
      awarded' = if (allowed) awarded.set(c, amount) else awarded,
      told' = if (allowed) told.set(c, told.get(c).append(amount)) else told,
      early' = (early or (allowed and w == "運営が決める" and clock == 0)),
    }
  }
  action stutter = all { clock' = clock, result' = result, awarded' = awarded, seen' = seen, told' = told, early' = early }
  action stepWith(waits: bool, recheck: bool, whole: bool): bool = {
    nondet c = CLAIMS.oneOf()
    nondet w = WAYS.oneOf()
    any { tick, read(c, w, waits), commit(c, w, recheck, whole), stutter }
  }

  // 一つの争いで、当事者に額を伝えるのは一度だけである。
  val toldOnce = CLAIMS.forall(c => told.get(c).length() <= 1)
  // 一つの傷に認めた額の合計は、直す費用を超えない。
  val withinCost = CLAIMS.fold(0, (acc, c) => acc + awarded.get(c)) <= COST
  // 運営は、証拠の期限が過ぎる前に決めない。
  val neverEarly = not(early)

  action step = stepWith(true, true, true)
  action r(c: str, w: str): bool = read(c, w, true)
  action c(d: str, w: str): bool = commit(d, w, true, true)

  // BDD-REFUND-AND-CHARGE-032：証拠の期限の後に、運営が決める。
  run decidedTest = init.then(tick).then(r("柏木", "運営が決める")).then(c("柏木", "運営が決める")).expect(awarded.get("柏木") == 14)
  // BDD-REFUND-AND-CHARGE-054：期限の到来が読んだ後に、運営の決定が先に確定する。運営の処理は、期限の前に読んでいる。
  run decidedFirstTest = init.then(tick).then(r("柏木", "運営が決める")).then(tick).then(r("柏木", "期限が来る"))
    .then(c("柏木", "運営が決める")).then(c("柏木", "期限が来る")).expect(awarded.get("柏木") == 14 and told.get("柏木") == [14])
  // BDD-REFUND-AND-CHARGE-055：二人とも、まだだれも認めていないと読む。
  run bothAdmitTest = init.then(r("深町", "認める")).then(r("柏木", "認める")).then(c("深町", "認める")).then(c("柏木", "認める"))
    .expect(awarded.get("深町") == 14 and awarded.get("柏木") == 0)
  // BDD-REFUND-AND-CHARGE-033：証拠の期限の前は、決められない。
  run tooEarlyTest = init.then(r("柏木", "運営が決める")).fail()
  // BDD-REFUND-AND-CHARGE-044：決まらないまま期限が来る。
  run expiredTest = init.then(tick).then(tick).then(r("柏木", "期限が来る")).then(c("柏木", "期限が来る")).expect(told.get("柏木") == [0])
}
