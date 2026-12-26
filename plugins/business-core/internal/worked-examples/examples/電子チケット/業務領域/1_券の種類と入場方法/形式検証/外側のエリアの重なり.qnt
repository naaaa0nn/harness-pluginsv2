// 外側のエリアの変更が重なっても、外側をたどると、外側の無いエリアに着くか（直した後）。
// 確かめる決まりと性質：
//   入場方法の業務知識「状態不変条件4」、BDD-EVENT-SETTINGS-012 → everyAreaReachesOutside
//
// 外側のエリアを変えることは、「読む」と「確定する」の二歩に分ける。二つの変更が重なる。
// 確定の時点の、すべてのエリアの外側でたどり直し、自分に戻るなら拒む。
//
// 捨てたもの：ほかの入場方法の値、売り始めること（「買った時の約束.qnt」で調べる）、別のイベントのエリア（「外側のエリアの形.als」で調べる）。
// エリアは、東の広場（east）、西の広場（west）、桟敷（box）の三つである。
//
//   everyAreaReachesOutside どのエリアも、外側をたどると、外側の無いエリアに着く
//
//   quint verify "外側のエリアの重なり.qnt" --backend=tlc --invariants everyAreaReachesOutside → 違反なし
//   quint test "外側のエリアの重なり.qnt" → 前件に届く例
module outer_area {
  pure val AREAS: Set[str] = Set("east", "west", "box")
  pure val CHANGES: Set[str] = Set("p", "q")

  // 外側を一つたどる。"none" は、外側が無いことを表す。
  pure def outward(outers: str -> str, a: str): str = if (a == "none") "none" else outers.get(a)
  // エリアは三つなので、三つたどっても終わらなければ、輪になっている。
  pure def reachesOutside(outers: str -> str, a: str): bool =
    outward(outers, outward(outers, outward(outers, a))) == "none"

  var outer: str -> str                    // エリアごとの、外側のエリア
  var pending: str -> Set[(str, str)]      // 読み終えて確定を待つ変更：(直すエリア, 新しい外側)

  action init = all { outer' = AREAS.mapBy(_ => "none"), pending' = CHANGES.mapBy(_ => Set()) }
  // 読んだ時点でたどり、戻るなら、ここで拒む。
  action readForChange(c: str, a: str, newOuter: str): bool = all {
    pending.get(c) == Set(), reachesOutside(outer.set(a, newOuter), a),
    pending' = pending.set(c, Set((a, newOuter))), outer' = outer,
  }
  // 確定の時点の値でたどり直し、戻るなら拒む。
  action confirmChange(c: str): bool = {
    nondet x = pending.get(c).oneOf()
    all {
      outer' = if (reachesOutside(outer.set(x._1, x._2), x._1)) outer.set(x._1, x._2) else outer,
      pending' = pending.set(c, Set()),
    }
  }
  action stutter = all { outer' = outer, pending' = pending }
  action step = {
    nondet c = CHANGES.oneOf()
    nondet a = AREAS.oneOf()
    nondet newOuter = AREAS.union(Set("none")).oneOf()
    any { readForChange(c, a, newOuter), confirmChange(c), stutter }
  }

  val everyAreaReachesOutside = AREAS.forall(a => reachesOutside(outer, a))

  // 前件に届く例
  // BDD-EVENT-SETTINGS-012：互いを外側にする変更が重なると、後の変更は拒まれ、西の広場の外側は無いままである。
  run eachOtherTest =
    init.then(readForChange("q", "west", "east")).then(readForChange("p", "east", "west"))
      .then(confirmChange("p")).then(confirmChange("q"))
      .expect(outer.get("east") == "west" and outer.get("west") == "none" and pending.get("q") == Set())
  // 重なっても輪にならなければ、どちらも通る。三段に重なる。
  run bothAcceptedTest =
    init.then(readForChange("p", "box", "west")).then(readForChange("q", "west", "east"))
      .then(confirmChange("p")).then(confirmChange("q"))
      .expect(outer == Map("box" -> "west", "west" -> "east", "east" -> "none"))
}
