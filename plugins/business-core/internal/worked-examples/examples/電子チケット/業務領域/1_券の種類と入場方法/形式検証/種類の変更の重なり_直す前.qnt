// 種類の変更の重なり.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module kind_changes_before {
  pure val CHANGES: Set[str] = Set("p", "q")

  var price: int                          // 券の値段
  var uses: int                           // 会場に入れる回数
  var accepted: (int, int)                // 項目ごとの、最後に成立した変更の値：(値段, 回数)
  // 確定を待つ変更：(直す項目, 値段, 回数)。直さない項目には、読んだ時の値が入る。
  var pending: str -> Set[(str, int, int)]

  action init = all { price' = 1, uses' = 1, accepted' = (1, 1), pending' = CHANGES.mapBy(_ => Set()) }
  action read(c: str, which: str, p: int, u: int): bool = all {
    pending.get(c) == Set(), pending' = pending.set(c, Set((which, p, u))), price' = price, uses' = uses, accepted' = accepted,
  }
  action readForPrice(c: str, p: int): bool = read(c, "price", p, uses)
  action readForUses(c: str, u: int): bool = read(c, "uses", price, u)
  action write(c: str, which: str, p: int, u: int): bool = all {
    price' = p, uses' = u, pending' = pending.set(c, Set()),
    accepted' = if (which == "price") (p, accepted._2) else (accepted._1, u),
  }
  // 求めた項目だけを直し、もう一つの項目は、確定の時点の値のままにする。
  action confirm(c: str): bool = {
    nondet x = pending.get(c).oneOf()
    write(c, x._1, if (x._1 == "price") x._2 else price, if (x._1 == "uses") x._3 else uses)
  }
  action stutter = all { price' = price, uses' = uses, accepted' = accepted, pending' = pending }
  // 今の決まりのまま。
  action stepAsAgreed = {
    nondet c = CHANGES.oneOf()
    nondet n = Set(1, 2, 3).oneOf()
    any { readForPrice(c, n), readForUses(c, n), confirm(c), stutter }
  }
  action step = stepAsAgreed

  // 読んだ時の値ごと、すべての項目を書く。
  action confirmWhole(c: str): bool = {
    nondet x = pending.get(c).oneOf()
    write(c, x._1, x._2, x._3)
  }
  action stepWholeKind = {
    nondet c = CHANGES.oneOf()
    nondet n = Set(1, 2, 3).oneOf()
    any { readForPrice(c, n), readForUses(c, n), confirmWhole(c), stutter }
  }

  val acceptedChangesStay = accepted == (price, uses)
}
