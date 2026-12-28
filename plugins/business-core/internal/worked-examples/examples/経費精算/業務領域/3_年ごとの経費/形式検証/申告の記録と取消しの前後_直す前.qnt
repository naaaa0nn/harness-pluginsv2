// 申告の記録と取消しの前後.qnt の決まりを、一つずつ外す。w が外した決まりの名前で、asAgreed は何も外さない。
// 状態と性質の意味は 申告の記録と取消しの前後.qnt と同じである。結果は検証の記録.md にある。
module filing_and_cancel_before {
  pure val CLAIMS: Set[int] = Set(1, 2, 3)
  pure val AMOUNT: int -> int = Map(1 -> 2, 2 -> 2, 3 -> 1)
  type Filing = { by: int, items: Set[int], total: int }
  var st: int -> str              // 立替ごとの pending（申請中）、approved（承認）、cancelled（取消し）
  var filed: bool                 // 申告を済ませた
  var used: Set[int]              // 申告に使った内訳
  var waiting: Set[int]           // 記録はまだ無いと読み、確定を待つ画面
  var rows: Set[Filing]           // 残った申告の記録
  var onlyByTotal: bool           // 差の額が0でない時だけ、変わった立替を示す

  pure def sum(s: Set[int]): int = s.fold(0, (a, c) => a + AMOUNT.get(c))
  val now: Set[int] = CLAIMS.filter(c => st.get(c) == "approved")

  action init = all { st' = CLAIMS.mapBy(_ => "pending"), filed' = false, used' = Set(), waiting' = Set(), rows' = Set(), onlyByTotal' = false }
  action approve(c: int): bool = all { st.get(c) == "pending", st' = st.set(c, "approved"), filed' = filed, used' = used, waiting' = waiting, rows' = rows }
  action cancel(w: str, c: int): bool = all {
    st.get(c) == "approved", st' = st.set(c, "cancelled"), filed' = filed, used' = used, waiting' = waiting,
    rows' = if (w == "rewriteOnCancel") rows.map(r => { val left = r.items.exclude(Set(c)) { ...r, items: left, total: sum(left) } }) else rows,
  }
  // 事業主が、その時の年の経費を使って申告する。
  action file = all { not(filed), filed' = true, used' = now, st' = st, waiting' = waiting, rows' = rows }
  // 事業主が、申告の記録を始める。二つの画面から始めることもある。
  action begin(w: int): bool = all { filed, not(w.in(waiting)), rows == Set(), waiting' = waiting.union(Set(w)), st' = st, filed' = filed, used' = used, rows' = rows }
  // 確定する時に記録が無ければ、申告に使った合計と内訳を一緒に残す。
  action record(w: str, by: int): bool = all {
    by.in(waiting), waiting' = waiting.exclude(Set(by)),
    rows' = if (rows == Set() or w == "recordAsRead") rows.union(Set({
      by: by, items: if (w.in(Set("recordNow", "itemsNow"))) now else used, total: if (w == "recordNow") sum(now) else sum(used),
    })) else rows,
    st' = st, filed' = filed, used' = used,
  }
  action stutter = all { st' = st, filed' = filed, used' = used, waiting' = waiting, rows' = rows }
  action plan(w: str): bool = {
    nondet c = CLAIMS.oneOf()
    nondet by = Set(1, 2).oneOf()
    all { any { approve(c), cancel(w, c), file, begin(by), record(w, by), stutter }, onlyByTotal' = (w == "showByTotal") }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")                // 決まりを外さない。どの性質も通る
  action stepRecordAsRead = plan("recordAsRead")        // 確定する時に、同じ年の記録が無いかを確かめ直さない
  action stepRecordNow = plan("recordNow")              // 申告に使った額ではなく、記録する時の額と内訳を残す
  action stepItemsNow = plan("itemsNow")                // 合計は申告に使ったもの、内訳は記録する時のものを残す
  action stepRewriteOnCancel = plan("rewriteOnCancel")  // 取り消した時に、申告の記録も書き換える
  action stepShowByTotal = plan("showByTotal")          // 差の額が0なら、内訳が変わっていても何も示さない

  // 画面に示す、申告の後に増えた立替と減った立替
  def shown(r: Filing): Set[int] =
    if (onlyByTotal and sum(now) == r.total) Set() else now.exclude(r.items).union(r.items.exclude(now))

  val oneFiling = rows.size() <= 1
  val filedAsUsed = rows.forall(r => r.items == used and r.total == sum(used))
  // 左が画面に示す差、右がその理由になる立替の額である。
  val changeExplained = rows.forall(r => sum(now) - r.total == sum(now.exclude(r.items)) - sum(r.items.exclude(now)))
  val changeShown = rows.forall(r => now == r.items or shown(r) != Set())
}
