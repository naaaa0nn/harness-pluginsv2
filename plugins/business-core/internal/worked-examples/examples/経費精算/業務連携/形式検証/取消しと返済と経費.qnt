// 取消しが、振込、振込の記録、申告、申告の記録とどの順で起きても、返済と年の経費の答えが食い違わないか。
// 決まり：立替の取消しの業務連携の「取り消した立替を、返すお金にも年の経費にも残さない」「取り消す前に起きたことは、取り消した後でも記録できる」。
//
//   nothingLeft  取り消した立替に、返す額も年の経費も残らない
//   sameAnswer   振込と申告を記録し終えれば、順番によらず、返してもらう額と申告との差が事実と合う
//
// 承認された立替が一件ある。振込も申告も一回とする。額は1とする。
// 時刻の代わりに、振込が取消し以前かどうかを持つ。
module cancel_across {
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
  action cancel = all { not(cancelled), cancelled' = true, repayKnows' = true, yearKnows' = true, paid' = paid, entry' = entry, used' = used, filed' = filed }
  action pay = all { paid == "no", paid' = if (cancelled) "after" else "before", cancelled' = cancelled, repayKnows' = repayKnows, yearKnows' = yearKnows, entry' = entry, used' = used, filed' = filed }
  // 取消しを知っていれば、取消し以前の振込だけを記録する。
  action enter = all {
    paid != "no", entry == "no", entry' = if (repayKnows and paid == "after") "refused" else "kept",
    cancelled' = cancelled, repayKnows' = repayKnows, yearKnows' = yearKnows, paid' = paid, used' = used, filed' = filed,
  }
  action file = all { used == -1, used' = expense, cancelled' = cancelled, repayKnows' = repayKnows, yearKnows' = yearKnows, paid' = paid, entry' = entry, filed' = filed }
  action recordFiling = all { used != -1, filed == -1, filed' = used, cancelled' = cancelled, repayKnows' = repayKnows, yearKnows' = yearKnows, paid' = paid, entry' = entry, used' = used }
  action stutter = all { cancelled' = cancelled, repayKnows' = repayKnows, yearKnows' = yearKnows, paid' = paid, entry' = entry, used' = used, filed' = filed }
  action step = any { cancel, pay, enter, file, recordFiling, stutter }

  val nothingLeft = cancelled implies (owed == 0 and expense == 0)
  val settled = cancelled and entry != "no" and filed != -1
  val sameAnswer = settled implies (giveBack == (if (paid == "before") 1 else 0) and expense - filed == 0 - used)

  // 振込と申告を記録した後に取り消す。
  run cancelLastTest = init.then(pay).then(enter).then(file).then(recordFiling).then(cancel).expect(giveBack == 1 and expense - filed == -1)
  // 振り込み、申告し、取り消した後で、二つとも記録する。BDD-CLAIM-CANCELLATION-001 より、申告の記録も遅い場合である。
  run cancelBeforeRecordsTest = init.then(pay).then(file).then(cancel).then(enter).then(recordFiling).expect(giveBack == 1 and owed == 0 and expense - filed == -1)
  // 返す前、申告する前に取り消す。返す額も経費も、差も無い。
  run cancelFirstTest = init.then(cancel).then(file).then(recordFiling).expect(owed == 0 and giveBack == 0 and expense - filed == 0)
}
