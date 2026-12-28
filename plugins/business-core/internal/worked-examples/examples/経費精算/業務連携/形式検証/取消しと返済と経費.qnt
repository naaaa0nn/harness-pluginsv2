// 取消し、振込、振込の記録、申告、申告の記録がどの順で起きても、未返済額と年の経費の答えが食い違わないかを調べる。
// 検証する資料：立替の取消しの抽象モデル。注記の I、A、O は、その資料の記号である。
// 承認した立替が一件あり、額は1とする。振込も申告も一回とする。時刻の代わりに、振込が取消し以前かどうかを持つ。
module cancel_across {
  var cancelled: bool              // 立替を取り消した
  var repayKnows: bool             // 返済が、その取消しを使っている
  var yearKnows: bool              // 年ごとの経費が、その取消しを使っている
  var paid: str                    // 実際の振込。no（無し）、before（取消し以前。同じ時刻を含む）、after（取消しの後）
  var entry: str                   // 振込の記録。no（まだ）、kept（残した）、refused（断った）
  var used: int                    // 申告の合計。まだなら -1
  var filed: int                   // 申告の合計。まだなら -1、断ったら -2

  // ---- 導く値。返済と年ごとの経費は、それぞれが使っている取消しから答えを出す ----
  val owed = if (repayKnows or entry == "kept") 0 else 1
  val back = if (repayKnows and entry == "kept") 1 else 0
  val expense = if (yearKnows) 0 else 1

  action init = all { cancelled' = false, repayKnows' = false, yearKnows' = false, paid' = "no", entry' = "no", used' = -1, filed' = -1 }
  action keepCancel = all { cancelled' = cancelled, repayKnows' = repayKnows, yearKnows' = yearKnows }
  // O1 一つの取消しを、返済と年ごとの経費が同時に使い始める。
  action cancel(off: str): bool = all {
    not(cancelled), cancelled' = true, repayKnows' = (off != "repayLate"), yearKnows' = (off != "yearLate"),
    paid' = paid, entry' = entry, used' = used, filed' = filed,
  }
  // 遅れていた方が、後から同じ取消しを使い始める。今の決まりでは、何も変わらない。
  action catchUp = all { cancelled, repayKnows' = true, yearKnows' = true, cancelled' = cancelled, paid' = paid, entry' = entry, used' = used, filed' = filed }
  action pay = all { paid == "no", paid' = if (cancelled) "after" else "before", keepCancel, entry' = entry, used' = used, filed' = filed }
  // O2 取り消した立替には、取消し以前の振込だけを記録する。
  action enter(off: str): bool = all {
    paid != "no", entry == "no",
    entry' = if (repayKnows and ((paid == "after" and off != "anyTransfer") or off == "refuseTransfer")) "refused" else "kept",
    keepCancel, paid' = paid, used' = used, filed' = filed,
  }
  // 事業主が、その時の年の経費を使って申告する。
  action declare = all { used == -1, used' = expense, keepCancel, paid' = paid, entry' = entry, filed' = filed }
  // O3 申告の合計を、取り消した後でも、そのまま記録する。
  action file(off: str): bool = all {
    used != -1, filed == -1,
    filed' = if (off == "refuseFiling" and yearKnows and used == 1) -2 else if (off == "recordNow") expense else used,
    keepCancel, paid' = paid, entry' = entry, used' = used,
  }
  action stutter = all { keepCancel, paid' = paid, entry' = entry, used' = used, filed' = filed }
  action plan(off: str): bool = any { cancel(off), catchUp, pay, enter(off), declare, file(off), stutter }
  // 今の決まり：どの条件も外さない。
  action step = plan("")

  // I1 取り消した立替に、未返済額も年の経費も残らない。
  val nothingLeft = cancelled implies (owed == 0 and expense == 0)
  // I2 取り消した立替の、従業員から返してもらう額は、記録を終えれば、取消し以前に渡したお金と同じである。
  val backAsPaid = (cancelled and entry != "no") implies back == (if (paid == "before") 1 else 0)
  // I3 取り消した立替の、申告との差は、記録を終えれば、申告に使った額だけマイナスである。
  val gapAsUsed = (cancelled and filed != -1) implies expense - filed == 0 - used
  // A1 取り消す前の振込と申告の記録を、取り消した後でも断らない。A2 取り消した後の振込は、記録しない。
  val earlierIsAccepted = (paid == "before" implies entry != "refused") and filed != -2
  val laterIsRefused = paid == "after" implies entry != "kept"

  // 振込と申告を記録した後に取り消す。
  run cancelLastTest = init.then(pay).then(enter("")).then(declare).then(file("")).then(cancel("")).expect(back == 1 and expense - filed == -1)
  // 振り込み、申告し、取り消した後で、二つとも記録する。
  run cancelBeforeRecordsTest = init.then(pay).then(declare).then(cancel("")).then(enter("")).then(file("")).expect(back == 1 and owed == 0 and expense - filed == -1)
  // 返済する前、申告する前に取り消す。未返済額も経費も、申告との差も無い。
  run cancelFirstTest = init.then(cancel("")).then(declare).then(file("")).expect(owed == 0 and back == 0 and expense - filed == 0)
  // 返済する前、申告した後に取り消す。未返済額が無くなっても、申告との差は出る。
  run cancelUnpaidTest = init.then(declare).then(file("")).then(cancel("")).expect(owed == 0 and back == 0 and expense - filed == -1)
  // 取り消した後に振り込む。従業員から返してもらう額には出ない。
  run payAfterCancelTest = init.then(cancel("")).then(pay).then(enter("")).expect(entry == "refused" and back == 0)
}
