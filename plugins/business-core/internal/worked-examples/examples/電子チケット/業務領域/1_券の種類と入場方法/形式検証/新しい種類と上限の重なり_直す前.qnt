// 新しい種類と上限の重なり.qnt の決まりを、一つずつ変える。w が、変えた決まりの名前である。asAgreed は、今の決まりと同じに動く。
// 状態と性質の意味は、新しい種類と上限の重なり.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module new_kind_before {
  type Setting = { limit: int, issueFrom: int }     // 一人の上限と、発券の始まり
  pure val SETTINGS: Set[Setting] = tuples(Set(1, 2), Set(1, 2)).map(((n, d)) => { limit: n, issueFrom: d })
  var price: bool                 // 種類の値段が有効である
  var rights: int                 // 有効な権利の数。二つでそろう
  var onSale: bool
  var setting: Setting
  var posted: Set[Setting]        // 売り場に示した値
  var changing: Set[Setting]      // 売り始めていないと読み終え、確定を待つ変更
  var starting: Set[Setting]      // 確定を待つ売り始めが読んだ値
  var soldWith: Set[(bool, int)]  // 売れた時の、値段の有無と、権利の数

  action init = all { price' = false, rights' = 0, onSale' = false, setting' = { limit: 2, issueFrom: 1 }, posted' = Set(), changing' = Set(), starting' = Set(), soldWith' = Set() }
  action keepKind = all { price' = price, rights' = rights, soldWith' = soldWith }
  action keepSetting = all { onSale' = onSale, setting' = setting, posted' = posted, changing' = changing, starting' = starting }
  val listed = price and rights > 0     // 売り場に出る。値段と、一つ以上の権利が読める
  // 新しい種類を、値段と二つの権利を一度に確定して決める。
  action decideKind(w: str): bool = all { w != "rightByRight", not(price), rights == 0, price' = true, rights' = 2, soldWith' = soldWith, keepSetting }
  action decideByPart(w: str): bool = all { w == "rightByRight", not(price) or rights < 2, price' = true, rights' = if (price) rights + 1 else rights, soldWith' = soldWith, keepSetting }
  action buy = all { onSale, listed, soldWith' = soldWith.union(Set((price, rights))), price' = price, rights' = rights, keepSetting }
  action readForChange(n: Setting): bool = all { not(onSale), changing == Set(), changing' = Set(n), onSale' = onSale, setting' = setting, posted' = posted, starting' = starting, keepKind }
  // 確定の時点で、もう売り始めていれば拒む。
  action confirmChange(w: str): bool = {
    nondet n = changing.oneOf()
    all { changing' = Set(), setting' = if (onSale and w != "changeAsRead") setting else n, onSale' = onSale, posted' = posted, starting' = starting, keepKind }
  }
  action readForStart = all { not(onSale), starting == Set(), starting' = Set(setting), onSale' = onSale, setting' = setting, posted' = posted, changing' = changing, keepKind }
  // 確定の時点の値が、売り場に示す値と違えば拒む。
  action confirmStart(w: str): bool = {
    nondet n = starting.oneOf()
    all { starting' = Set(), onSale' = (n == setting or w == "startAsRead"), posted' = if (n == setting or w == "startAsRead") Set(n) else posted, setting' = setting, changing' = changing, keepKind }
  }
  action stutter = all { keepKind, keepSetting }
  action plan(w: str): bool = {
    nondet n = SETTINGS.oneOf()
    any { decideKind(w), decideByPart(w), buy, readForChange(n), confirmChange(w), readForStart, confirmStart(w), stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")              // 決まりを変えない。どの性質も通る
  action stepRightByRight = plan("rightByRight")      // 値段と権利を、一つずつ確定する
  action stepChangeAsRead = plan("changeAsRead")      // 変更を確定する時に、売り始めたかを確かめ直さない
  action stepStartAsRead = plan("startAsRead")        // 売り始めを確定する時に、値が変わったかを確かめ直さない

  val soldWhole = soldWith.forall(((p, r)) => p and r == 2)
  val limitFixedAfterSale = onSale implies posted == Set(setting)
}
