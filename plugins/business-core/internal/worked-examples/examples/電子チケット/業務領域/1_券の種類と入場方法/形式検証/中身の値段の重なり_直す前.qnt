// 中身の値段の重なり.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module contents_price_before {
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
  // 今の決まりのまま。
  action stepAsAgreed = {
    nondet c = CHANGES.oneOf()
    nondet a = AREAS.oneOf()
    nondet r = Set((5, 1), (6, 1), (7, 1), (5, 2)).oneOf()
    nondet newPrice = 10.to(20).oneOf()
    any { readForChange(c, a, r, newPrice), confirmChange(c), stutter }
  }
  action step = stepAsAgreed

  // 確定する時に、合計し直さない。
  action confirmChangeStale(c: str): bool = {
    nondet x = pending.get(c).oneOf()
    all {
      rights' = rights.set(x._1, x._2),
      price' = x._3,
      pending' = pending.set(c, Set()),
    }
  }
  action stepStale = {
    nondet c = CHANGES.oneOf()
    nondet a = AREAS.oneOf()
    nondet r = Set((5, 1), (6, 1), (7, 1), (5, 2)).oneOf()
    nondet newPrice = 10.to(20).oneOf()
    any { readForChange(c, a, r, newPrice), confirmChangeStale(c), stutter }
  }
  // 読む時に、合計を確かめない。
  action readForChangeUnchecked(c: str, a: str, r: (int, int), newPrice: int): bool = all {
    pending.get(c) == Set(),
    pending' = pending.set(c, Set((a, r, newPrice))), rights' = rights, price' = price,
  }
  action stepNoReadCheck = {
    nondet c = CHANGES.oneOf()
    nondet a = AREAS.oneOf()
    nondet r = Set((5, 1), (6, 1), (7, 1), (5, 2)).oneOf()
    nondet newPrice = 10.to(20).oneOf()
    any { readForChangeUnchecked(c, a, r, newPrice), confirmChange(c), stutter }
  }

  val contentsAddUpToPrice = total(rights) == price
}
