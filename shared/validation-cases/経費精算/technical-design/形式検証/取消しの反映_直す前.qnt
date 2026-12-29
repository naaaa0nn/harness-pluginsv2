// 取消しの反映.qnt の決まりを、一つずつ外す。結果は検証の記録.md にある。
module cancellation_before {
  import cancellation.* from "./取消しの反映"

  // 取消しと、返す額を、別々に確定する。
  // 破れる性質：freshAfterCancel
  action stepDueLate = plan("dueLate")

  // 取消しと、年別合計を、別々に確定する。
  // 破れる性質：freshAfterCancel
  action stepYearLate = plan("yearLate")

  // 取消しが確定した後に始まった読み取りにも、取り消す前の行を返す。
  // 破れる性質：freshAfterCancel
  action stepOldRead = plan("oldRead")

  // 今の経費と、減った立替を、別々の時点から読む。
  // 破れる性質：sameView
  action stepSplitRead = plan("splitRead")
}
