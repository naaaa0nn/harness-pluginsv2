// 取消しと返済と経費.qnt の決まりを、一つずつ外す。w が外した決まりの名前で、asAgreed は何も外さない。
// 状態と性質の意味は 取消しと返済と経費.qnt と同じである。結果は検証の記録.md にある。
module cancel_across_before {
  var cancelled: bool              // 立替を取り消した
  var repayKnows: bool             // 返済が、その取消しを使っている
  var yearKnows: bool              // 年ごとの経費が、その取消しを使っている
  var paid: str                    // 実際の振込。no（無し）、before（取消し以前。同じ時刻を含む）、after（取消しの後）
  var entry: str                   // 振込の記録。no（まだ）、kept（残した）、refused（断った）
  var used: int                    // 申告に使った合計。まだなら -1
  var filed: int                   // 記録した申告の合計。まだなら -1

  // 返済と年ごとの経費は、それぞれが使っている取消しから答えを出す。
  val owed = if (repayKnows or entry == "kept") 0 else 1
  val giveBack = if (repayKnows and entry == "kept") 1 else 0
  val expense = if (yearKnows) 0 else 1

  action init = all { cancelled' = false, repayKnows' = false, yearKnows' = false, paid' = "no", entry' = "no", used' = -1, filed' = -1 }
  // 一つの取消しを、返済と年ごとの経費が同時に使い始める。
  action cancel(w: str): bool = all { not(cancelled), cancelled' = true, repayKnows' = (w != "repayLate"), yearKnows' = (w != "yearLate"), paid' = paid, entry' = entry, used' = used, filed' = filed }
  // 遅れていた方が、後から同じ取消しを使い始める。
  action catchUp = all { cancelled, repayKnows' = true, yearKnows' = true, cancelled' = cancelled, paid' = paid, entry' = entry, used' = used, filed' = filed }
  action pay = all { paid == "no", paid' = if (cancelled) "after" else "before", cancelled' = cancelled, repayKnows' = repayKnows, yearKnows' = yearKnows, entry' = entry, used' = used, filed' = filed }
  // 取消しを知っていれば、取消し以前の振込だけを記録する。
  action enter(w: str): bool = all {
    paid != "no", entry == "no", entry' = if (repayKnows and (paid == "after" or w == "refuseCancelled")) "refused" else "kept",
    cancelled' = cancelled, repayKnows' = repayKnows, yearKnows' = yearKnows, paid' = paid, used' = used, filed' = filed,
  }
  action file = all { used == -1, used' = expense, cancelled' = cancelled, repayKnows' = repayKnows, yearKnows' = yearKnows, paid' = paid, entry' = entry, filed' = filed }
  action recordFiling(w: str): bool = all { used != -1, filed == -1, filed' = if (w == "recordNow") expense else used, cancelled' = cancelled, repayKnows' = repayKnows, yearKnows' = yearKnows, paid' = paid, entry' = entry, used' = used }
  action stutter = all { cancelled' = cancelled, repayKnows' = repayKnows, yearKnows' = yearKnows, paid' = paid, entry' = entry, used' = used, filed' = filed }
  action plan(w: str): bool = any { cancel(w), catchUp, pay, enter(w), file, recordFiling(w), stutter }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")                // 決まりを外さない。どの性質も通る
  action stepRepayLate = plan("repayLate")              // 返済だけが、遅れて取消しを使い始める
  action stepYearLate = plan("yearLate")                // 年ごとの経費だけが、遅れて取消しを使い始める
  action stepRefuseCancelled = plan("refuseCancelled")  // 取り消した立替には、いつの振込も記録しない
  action stepRecordNow = plan("recordNow")              // 申告に使った額ではなく、記録する時の額を残す

  val nothingLeft = cancelled implies (owed == 0 and expense == 0)
  val settled = cancelled and entry != "no" and filed != -1
  val sameAnswer = settled implies (giveBack == (if (paid == "before") 1 else 0) and expense - filed == 0 - used)
}
