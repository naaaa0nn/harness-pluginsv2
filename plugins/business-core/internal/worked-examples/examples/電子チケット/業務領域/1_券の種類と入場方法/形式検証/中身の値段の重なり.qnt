// 種類の中身の変更が重なっても、中身の値段の合計が、券の値段と同じか（直した後）。
// 確かめる決まりと性質：
//   券の種類の業務知識「状態不変条件1」、BDD-EVENT-SETTINGS-005、014 → contentsAddUpToPrice
//
// 中身を変えることは、「読む」と「確定する」の二歩に分ける。二つの変更が、同じ種類の、別々の権利を直す。
// 確定の時点の中身に、求めた変更を加えて合計し直し、券の値段と違えば拒む。
//
// 捨てたもの：日、外側の権利、適用し始める時点。権利は東の広場（east）と西の広場（west）の二つで、増えも減りもしない。
// 値段は100円を1とする。一回の値段と回数の組は、5を1回、6を1回、7を1回、5を2回の四つから選ぶ。
//
//   contentsAddUpToPrice 「一回の値段 × 回数」を足した額は、券の値段に等しい
//
//   quint verify "中身の値段の重なり.qnt" --backend=tlc --invariants contentsAddUpToPrice → 違反なし
//   quint test "中身の値段の重なり.qnt" → 前件に届く例
module contents_price {
  pure val AREAS: Set[str] = Set("east", "west")
  pure val CHANGES: Set[str] = Set("p", "q")

  pure def total(r: str -> (int, int)): int = AREAS.fold(0, (sum, a) => sum + r.get(a)._1 * r.get(a)._2)

  var rights: str -> (int, int)                     // 権利ごとの、一回の値段と回数
  var price: int                                    // 券の値段
  var pending: str -> Set[(str, (int, int), int)]   // 確定を待つ変更：(直す権利, 新しい一回の値段と回数, 新しい券の値段)

  action init = all {
    rights' = AREAS.mapBy(_ => (5, 1)), price' = 10, pending' = CHANGES.mapBy(_ => Set()),
  }
  // 読んだ時点で、合計が新しい券の値段と違えば、ここで拒む。
  action readForChange(c: str, a: str, r: (int, int), newPrice: int): bool = all {
    pending.get(c) == Set(), total(rights.set(a, r)) == newPrice,
    pending' = pending.set(c, Set((a, r, newPrice))), rights' = rights, price' = price,
  }
  // 確定の時点の中身で合計し直し、違えば拒む。
  action confirmChange(c: str): bool = {
    nondet x = pending.get(c).oneOf()
    val same = total(rights.set(x._1, x._2)) == x._3
    all {
      rights' = if (same) rights.set(x._1, x._2) else rights,
      price' = if (same) x._3 else price,
      pending' = pending.set(c, Set()),
    }
  }
  action stutter = all { rights' = rights, price' = price, pending' = pending }
  action step = {
    nondet c = CHANGES.oneOf()
    nondet a = AREAS.oneOf()
    nondet r = Set((5, 1), (6, 1), (7, 1), (5, 2)).oneOf()
    nondet newPrice = 10.to(20).oneOf()
    any { readForChange(c, a, r, newPrice), confirmChange(c), stutter }
  }

  val contentsAddUpToPrice = total(rights) == price

  // 前件に届く例
  // BDD-EVENT-SETTINGS-014：東を600円、券を1,100円にする変更が先に確定すると、西を700円、券を1,200円にする変更は拒まれる。
  run differentRightsTest =
    init.then(readForChange("p", "east", (6, 1), 11)).then(readForChange("q", "west", (7, 1), 12))
      .then(confirmChange("p")).then(confirmChange("q"))
      .expect(rights == Map("east" -> (6, 1), "west" -> (5, 1)) and price == 11 and pending.get("q") == Set())
  // 重ならなければ、続けて変えても、どちらも通る。
  run oneAfterAnotherTest =
    init.then(readForChange("p", "east", (6, 1), 11)).then(confirmChange("p"))
      .then(readForChange("q", "west", (7, 1), 13)).then(confirmChange("q"))
      .expect(rights == Map("east" -> (6, 1), "west" -> (7, 1)) and price == 13)
  // BDD-EVENT-SETTINGS-005：券の値段を変えずに、回数を増やすことはできない。
  run samePriceTest = init.then(readForChange("p", "east", (5, 2), 10)).fail()
}
