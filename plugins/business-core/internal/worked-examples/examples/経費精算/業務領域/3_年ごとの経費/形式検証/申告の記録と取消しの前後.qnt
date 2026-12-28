// 申告の記録と、取消しや遅れた承認が前後しても、申告に使った額と今の額の差を正しく示せるか。
// 決まり：年ごとの経費の業務知識の「申告を記録できる条件」「年の経費の計算」「申告との差の計算」。
//
//   oneFiling        一年の申告の記録は、一つまでである
//   filedAsUsed      記録した合計と内訳は、申告に使ったものと同じである
//   changeExplained  差は、申告の後に加わった立替と、取り消した立替の額で説明できる
//   changeShown      差の額が0でも、内訳が変わっていれば、変わった立替を示す
//
// 年が終わる前の記録を断ることは入れない。終わった年は元に戻らず、操作の順序で答えが変わらないためである。
// 同じ年の立替が三件あり、額は2、2、1とする。同じ額の二件を入れ、合計が同じで内訳が違う場合も含む。
module filing_and_cancel {
  pure val CLAIMS: Set[int] = Set(1, 2, 3)
  pure val AMOUNT: int -> int = Map(1 -> 2, 2 -> 2, 3 -> 1)
  type Filing = { by: int, items: Set[int], total: int }
  var st: int -> str              // 立替ごとの pending（申請中）、approved（承認）、cancelled（取消し）
  var filed: bool                 // 申告を済ませた
  var used: Set[int]              // 申告に使った内訳
  var waiting: Set[int]           // 記録はまだ無いと読み、確定を待つ画面
  var rows: Set[Filing]           // 残った申告の記録

  pure def sum(s: Set[int]): int = s.fold(0, (a, c) => a + AMOUNT.get(c))
  val now: Set[int] = CLAIMS.filter(c => st.get(c) == "approved")

  action init = all { st' = CLAIMS.mapBy(_ => "pending"), filed' = false, used' = Set(), waiting' = Set(), rows' = Set() }
  action approve(c: int): bool = all { st.get(c) == "pending", st' = st.set(c, "approved"), filed' = filed, used' = used, waiting' = waiting, rows' = rows }
  action cancel(c: int): bool = all { st.get(c) == "approved", st' = st.set(c, "cancelled"), filed' = filed, used' = used, waiting' = waiting, rows' = rows }
  // 事業主が、その時の年の経費を使って申告する。
  action file = all { not(filed), filed' = true, used' = now, st' = st, waiting' = waiting, rows' = rows }
  // 事業主が、申告の記録を始める。二つの画面から始めることもある。
  action begin(w: int): bool = all { filed, not(w.in(waiting)), rows == Set(), waiting' = waiting.union(Set(w)), st' = st, filed' = filed, used' = used, rows' = rows }
  // 確定する時に記録が無ければ、申告に使った合計と内訳を一緒に残す。
  action record(w: int): bool = all {
    w.in(waiting), waiting' = waiting.exclude(Set(w)),
    rows' = if (rows == Set()) Set({ by: w, items: used, total: sum(used) }) else rows,
    st' = st, filed' = filed, used' = used,
  }
  action stutter = all { st' = st, filed' = filed, used' = used, waiting' = waiting, rows' = rows }
  action step = {
    nondet c = CLAIMS.oneOf()
    nondet w = Set(1, 2).oneOf()
    any { approve(c), cancel(c), file, begin(w), record(w), stutter }
  }

  // 画面に示す、申告の後に増えた立替と減った立替
  pure def shown(r: Filing, today: Set[int]): Set[int] = today.exclude(r.items).union(r.items.exclude(today))

  val oneFiling = rows.size() <= 1
  val filedAsUsed = rows.forall(r => r.items == used and r.total == sum(used))
  // 左が画面に示す差、右がその理由になる立替の額である。
  val changeExplained = rows.forall(r => sum(now) - r.total == sum(now.exclude(r.items)) - sum(r.items.exclude(now)))

  val changeShown = rows.forall(r => now == r.items or shown(r, now) != Set())

  // 申告を記録した後に取り消す。差は−2になる。
  run cancelAfterRecordTest = init.then(approve(1)).then(file).then(begin(1)).then(record(1)).then(cancel(1))
    .expect(rows.forall(r => r.total == 2 and sum(now) - r.total == -2) and rows.size() == 1)
  // 申告した後、記録する前に取り消す。同じく差は−2になる。
  run cancelBeforeRecordTest = init.then(approve(1)).then(file).then(begin(1)).then(cancel(1)).then(record(1))
    .expect(rows.forall(r => r.total == 2 and sum(now) - r.total == -2) and rows.size() == 1)
  // 申告を記録した後に、遅れて承認する。差は1になる。
  run lateApprovalTest = init.then(approve(1)).then(file).then(begin(1)).then(record(1)).then(approve(3))
    .expect(rows.forall(r => sum(now) - r.total == 1) and rows.size() == 1)
  // 申告を記録した後に取り消し、同じ額の別の立替を承認する。差は0でも、二件を示す。
  run sameTotalTest = init.then(approve(1)).then(file).then(begin(1)).then(record(1)).then(cancel(1)).then(approve(2))
    .expect(rows.forall(r => sum(now) - r.total == 0 and shown(r, now) == Set(1, 2)) and rows.size() == 1)
  // 立替を一件も使わずに申告して記録した後に、遅れて承認する。差は1になり、増えた立替を示す。
  run emptyFilingTest = init.then(file).then(begin(1)).then(record(1)).then(approve(3))
    .expect(rows.forall(r => r.items == Set() and r.total == 0 and sum(now) - r.total == 1 and shown(r, now) == Set(3)) and rows.size() == 1)
  // 二つの画面が、どちらも記録は無いと読む。一つだけ残る。
  run bothRecordTest = init.then(approve(1)).then(file).then(begin(1)).then(begin(2)).then(record(1)).then(record(2)).expect(rows.map(r => r.by) == Set(1))
}
