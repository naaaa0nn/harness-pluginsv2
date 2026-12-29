// 取消しと返済と経費から、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module cancel_across_before {
  import cancel_across.* from "./取消しと返済と経費"

  // 立替の取消しの業務連携「取り消した立替を、未返済額にも年の経費にも残さない」：事業主が立替を取り消すと、プロダクトはその立替の未返済額を0円として示し、同時に支払年の経費から除く。
  // 立替の返済だけが、遅れて取消しを使い始める。
  // 破れる性質：nothingLeft
  action stepRepayLate = plan("repayLate")

  // 立替の取消しの業務連携「取り消した立替を、未返済額にも年の経費にも残さない」：事業主が立替を取り消すと、プロダクトはその立替の未返済額を0円として示し、同時に支払年の経費から除く。
  // 年ごとの経費だけが、遅れて取消しを使い始める。
  // 破れる性質：nothingLeft
  action stepYearLate = plan("yearLate")

  // 立替の取消しの業務連携「取り消す前に起きたことは、取り消した後でも記録できる」：立替を取り消した後に行った振込は、記録できない。
  // 取り消した後に行った振込も記録する。
  // 破れる性質：laterIsRefused
  action stepAnyTransfer = plan("anyTransfer")

  // 立替の取消しの業務連携「取り消す前に起きたことは、取り消した後でも記録できる」：振込日時が取消し日時以前の振込。
  // 取り消した立替には、いつの振込も記録しない。
  // 破れる性質：backAsPaid
  action stepRefuseTransfer = plan("refuseTransfer")

  // 立替の取消しの業務連携「取り消す前に起きたことは、取り消した後でも記録できる」：事業主は、取り消した立替を含めたまま、申告に使った合計と内訳を記録する。
  // 取り消した立替を内訳に入れた申告の記録を断る。
  // 破れる性質：earlierIsAccepted
  action stepRefuseFiling = plan("refuseFiling")

  // 立替の取消しの業務連携「取り消す前に起きたことは、取り消した後でも記録できる」：事業主は、取り消した立替を含めたまま、申告に使った合計と内訳を記録する。
  // 申告に使った額ではなく、記録する時の額を残す。
  // 破れる性質：gapAsUsed
  action stepRecordNow = plan("recordNow")
}
