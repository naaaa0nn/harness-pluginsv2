// 同じ種類の値段と回数を、二人が別々に変えることが重なっても、先の変更が消えないか。
// 決まりと性質：
//   券の種類と入場方法の永続化「操作が重なったとき」の、変更する種類の値段と権利の中身 → acceptedChangesStay
//
// 変えることは、「読む」と「確定する」の二歩に分ける。
//
// 写さないもの：外側の権利と使える日（「外側の権利の重なり.qnt」「日ごとの権利の重なり.qnt」で調べる）、売り始めること（「買った時の約束.qnt」で調べる）。
// 値段も回数も、大きさでは答えが変わらないので、1、2、3 の三つから選ぶ。
//
//   acceptedChangesStay どちらの項目も、その項目について最後に成立した変更の値のままである
module kind_changes {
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
  action step = {
    nondet c = CHANGES.oneOf()
    nondet n = Set(1, 2, 3).oneOf()
    any { readForPrice(c, n), readForUses(c, n), confirm(c), stutter }
  }

  val acceptedChangesStay = accepted == (price, uses)

  // 前件に届く例
  // 二人とも読んだ後に、値段の変更が先に確定しても、回数の変更の後に、新しい値段が残る。
  run bothAcceptedTest =
    init.then(readForPrice("p", 2)).then(readForUses("q", 3)).then(confirm("p")).then(confirm("q")).expect(price == 2 and uses == 3)
}
