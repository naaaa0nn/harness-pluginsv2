// 種類の中身の変更が重なっても、中身の値段の合計が、券の値段と同じか（直す前）。
// 確かめる決まり、性質、捨てたものは「中身の値段の重なり.qnt」と同じである。そこから、条件を一つずつ外した形を並べる。
//
//   quint run "中身の値段の重なり_直す前.qnt" --step=stepStale --invariant=contentsAddUpToPrice
//     → 違反。BDD-EVENT-SETTINGS-014 の重なりで、合計が券の値段と違う。
//   quint verify "中身の値段の重なり_直す前.qnt" --backend=tlc --step=stepNoReadCheck --invariants contentsAddUpToPrice → 違反なし。確定する時に判定し直すので、読んだ時点の判定は、早く断る役目だけを持つ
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
  action step = stepStale

  // 案1：確定する時に、合計し直さない。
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
  // 案2：読む時に、合計を確かめない。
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
