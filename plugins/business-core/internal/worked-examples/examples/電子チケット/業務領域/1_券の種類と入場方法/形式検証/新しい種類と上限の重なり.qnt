// 新しい券の種類を決めることと、売ることが重なっても、値段と権利のそろわない種類を売らないか。
// 一人の上限を変えることと、売り始めることが重なっても、売り始めた後の上限が変わらないか。
// 決まり：券の種類と入場方法の永続化「種類を新しく決めるときは値段とすべての権利がそろって有効になる」、入場方法の業務知識の状態不変条件1。
//
//   soldWhole              売れた券は、値段と、決めた権利をすべて持つ
//   limitFixedAfterSale    売り始めた後の一人の上限は、売り場に示したものと同じである
//
// 種類は一つで、権利は二つ入る。一人の上限は1枚か2枚、重なる変更は一件である。発券の始まりも、一人の上限と同じ形で変わるので、上限で代表させず、二つめの値として持つ。
//
//   quint verify "新しい種類と上限の重なり.qnt" --backend=tlc --invariants soldWhole limitFixedAfterSale → 違反なし
//   quint test "新しい種類と上限の重なり.qnt"
module new_kind {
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
  action decideKind = all { not(price), rights == 0, price' = true, rights' = 2, soldWith' = soldWith, keepSetting }
  action buy = all { onSale, listed, soldWith' = soldWith.union(Set((price, rights))), price' = price, rights' = rights, keepSetting }
  action readForChange(n: Setting): bool = all { not(onSale), changing == Set(), changing' = Set(n), onSale' = onSale, setting' = setting, posted' = posted, starting' = starting, keepKind }
  // 確定の時点で、もう売り始めていれば拒む。
  action confirmChange = {
    nondet n = changing.oneOf()
    all { changing' = Set(), setting' = if (onSale) setting else n, onSale' = onSale, posted' = posted, starting' = starting, keepKind }
  }
  action readForStart = all { not(onSale), starting == Set(), starting' = Set(setting), onSale' = onSale, setting' = setting, posted' = posted, changing' = changing, keepKind }
  // 確定の時点の値が、売り場に示す値と違えば拒む。
  action confirmStart = {
    nondet n = starting.oneOf()
    all { starting' = Set(), onSale' = (n == setting), posted' = if (n == setting) Set(n) else posted, setting' = setting, changing' = changing, keepKind }
  }
  action stutter = all { keepKind, keepSetting }
  action step = {
    nondet n = SETTINGS.oneOf()
    any { decideKind, buy, readForChange(n), confirmChange, readForStart, confirmStart, stutter }
  }

  val soldWhole = soldWith.forall(((p, r)) => p and r == 2)
  val limitFixedAfterSale = onSale implies posted == Set(setting)

  // 正常に終わった例：売り始めた後に、新しい種類を決めて売る。
  run newKindTest = init.then(readForStart).then(confirmStart).then(decideKind).then(buy).expect(soldWith == Set((true, 2)))
  // 場面に届いた例：上限の変更が読んだ後に、売り始めが先に確定する。
  run startedFirstTest = init.then(readForChange({ limit: 1, issueFrom: 1 })).then(readForStart).then(confirmStart).then(confirmChange).expect(onSale and setting.limit == 2)
  // 場面に届いた例：発券の始まりの変更が、先に確定する。売り始めは、読み直す。
  run changedFirstTest = init.then(readForStart).then(readForChange({ limit: 2, issueFrom: 2 })).then(confirmChange).then(confirmStart).expect(not(onSale))
}
