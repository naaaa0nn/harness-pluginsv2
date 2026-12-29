// 取消し、振込、振込の記録、申告、申告の記録がどの順で起きても、未返済額と年の経費の答えが食い違わないかを調べる。
// 検証する資料：立替の取消しの業務連携。返済と年ごとの経費の計算は、それぞれの業務知識に従う。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 承認した立替が一件あり、額は1とする。振込も申告も一回とする。時刻の代わりに、振込が取消し以前かどうかを持つ。
module cancel_across {
  var cancelled: bool              // 立替を取り消した
  var repayKnows: bool             // 返済が、その取消しを使っている
  var yearKnows: bool              // 年ごとの経費が、その取消しを使っている
  var paid: str                    // 実際の振込。「無い」「取消し日時以前」「取り消した後」のどれか。取消し日時と同じ時刻は「取消し日時以前」に含む
  var entry: str                   // 振込の記録。「無い」「残した」「断った」のどれか
  var used: int                    // 税務署に申告した時の、この立替の額。まだ申告していなければ -1
  var filed: int                   // 申告の記録に残した、この立替の額。まだ記録していなければ -1、断ったら -2

  // ---- 導く値。返済と年ごとの経費は、それぞれが使っている取消しから答えを出す ----
  // owed は未返済額、back は従業員から返してもらう額、expense は年の経費に入る額である。
  // 立替の返済の業務知識「未返済額と従業員から返してもらう額の計算」：承認した後は、プロダクトが、立替一件ごとに、取消しと振込の記録があるかどうかで二つの額を決める。
  val owed = if (repayKnows or entry == "残した") 0 else 1
  val back = if (repayKnows and entry == "残した") 1 else 0
  // 年ごとの経費の業務知識「年の経費の計算」：支払年がその年で、「承認」になっている立替の支払額を、すべて足す。
  val expense = if (yearKnows) 0 else 1

  action init = all { cancelled' = false, repayKnows' = false, yearKnows' = false, paid' = "無い", entry' = "無い", used' = -1, filed' = -1 }
  action keepCancel = all { cancelled' = cancelled, repayKnows' = repayKnows, yearKnows' = yearKnows }
  // 立替の取消しの業務連携「取り消した立替を、未返済額にも年の経費にも残さない」：事業主が立替を取り消すと、プロダクトはその立替の未返済額を0円として示し、同時に支払年の経費から除く。
  // 立替の取消しの業務連携「連携する事実と識別方法」：一件の立替を取り消せるのは一度だけなので、立替が同じなら、同じ取消しである。
  // 立替の申請と承認の業務知識「取消しの条件」：返済した後でも、支払年の申告を済ませた後でも取り消せる。
  action cancel(off: str): bool = all {
    not(cancelled), cancelled' = true, repayKnows' = (off != "repayLate"), yearKnows' = (off != "yearLate"),
    paid' = paid, entry' = entry, used' = used, filed' = filed,
  }
  // 遅れていた方が、後から同じ取消しを使い始める。今の決まりでは、何も変わらない。
  action catchUp = all { cancelled, repayKnows' = true, yearKnows' = true, cancelled' = cancelled, paid' = paid, entry' = entry, used' = used, filed' = filed }
  action pay = all { paid == "無い", paid' = if (cancelled) "取り消した後" else "取消し日時以前", keepCancel, entry' = entry, used' = used, filed' = filed }
  // 立替の取消しの業務連携「取り消す前に起きたことは、取り消した後でも記録できる」：振込日時が取消し日時以前の振込。
  // 立替の取消しの業務連携「取り消す前に起きたことは、取り消した後でも記録できる」：立替を取り消した後に行った振込は、記録できない。
  action enter(off: str): bool = all {
    paid != "無い", entry == "無い",
    entry' = if (repayKnows and ((paid == "取り消した後" and off != "anyTransfer") or off == "refuseTransfer")) "断った" else "残した",
    keepCancel, paid' = paid, used' = used, filed' = filed,
  }
  // 事業主が、その時の年の経費を使って、税務署に申告する。
  action declare = all { used == -1, used' = expense, keepCancel, paid' = paid, entry' = entry, filed' = filed }
  // 立替の取消しの業務連携「取り消す前に起きたことは、取り消した後でも記録できる」：事業主は、取り消した立替を含めたまま、申告に使った合計と内訳を記録する。
  action file(off: str): bool = all {
    used != -1, filed == -1,
    filed' = if (off == "refuseFiling" and yearKnows and used == 1) -2 else if (off == "recordNow") expense else used,
    keepCancel, paid' = paid, entry' = entry, used' = used,
  }
  action stutter = all { keepCancel, paid' = paid, entry' = entry, used' = used, filed' = filed }
  action plan(off: str): bool = any { cancel(off), catchUp, pay, enter(off), declare, file(off), stutter }
  // 今の決まり：どの条件も外さない。
  action step = plan("")

  // 立替の取消しの業務連携「常に成り立つ条件」：取り消した立替は、未返済額が0円で、年の経費にも入っていない。
  val nothingLeft = cancelled implies (owed == 0 and expense == 0)
  // 事業主が振込を記録しようとした後の額を調べる。
  // 立替の取消しの業務連携「常に成り立つ条件」：プロダクトは、取消し前に振り込んだ額を従業員から返してもらう額として示す。申告の内訳に入れた立替は、申告との差に減った立替として示す。
  val backAsPaid = (cancelled and entry != "無い") implies back == (if (paid == "取消し日時以前") 1 else 0)
  // 事業主が申告を記録しようとした後の、申告との差を調べる。
  // 立替の取消しの業務連携「常に成り立つ条件」：プロダクトは、取消し前に振り込んだ額を従業員から返してもらう額として示す。申告の内訳に入れた立替は、申告との差に減った立替として示す。
  val gapAsUsed = (cancelled and filed != -1) implies expense - filed == 0 - used
  // 立替の取消しの業務連携「取り消す前に起きたことは、取り消した後でも記録できる」：振込か申告を記録する前に立替を取り消しても、次の二つは記録できる。
  // 立替の取消しの業務連携「取り消す前に起きたことは、取り消した後でも記録できる」：振込日時が取消し日時以前の振込。
  // 立替の取消しの業務連携「取り消す前に起きたことは、取り消した後でも記録できる」：事業主は、取り消した立替を含めたまま、申告に使った合計と内訳を記録する。
  val earlierIsAccepted = (paid == "取消し日時以前" implies entry != "断った") and filed != -2
  // 立替の取消しの業務連携「取り消す前に起きたことは、取り消した後でも記録できる」：立替を取り消した後に行った振込は、記録できない。
  val laterIsRefused = paid == "取り消した後" implies entry != "残した"

  // 振込と申告を記録した後に取り消す。
  run cancelLastTest = init.then(pay).then(enter("")).then(declare).then(file("")).then(cancel("")).expect(back == 1 and expense - filed == -1)
  // 振り込み、申告し、取り消した後で、二つとも記録する。
  run cancelBeforeRecordsTest = init.then(pay).then(declare).then(cancel("")).then(enter("")).then(file("")).expect(back == 1 and owed == 0 and expense - filed == -1)
  // 返済する前、申告する前に取り消す。未返済額も経費も、申告との差も無い。
  run cancelFirstTest = init.then(cancel("")).then(declare).then(file("")).expect(owed == 0 and back == 0 and expense - filed == 0)
  // 返済する前、申告した後に取り消す。未返済額が無くなっても、申告との差は出る。
  run cancelUnpaidTest = init.then(declare).then(file("")).then(cancel("")).expect(owed == 0 and back == 0 and expense - filed == -1)
  // 取り消した後に振り込む。従業員から返してもらう額には出ない。
  run payAfterCancelTest = init.then(cancel("")).then(pay).then(enter("")).expect(entry == "断った" and back == 0)
}
