// 外側のエリアの重なり.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module outer_area_before {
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
  // 今の決まりのまま。
  action stepAsAgreed = {
    nondet c = CHANGES.oneOf()
    nondet a = AREAS.oneOf()
    nondet newOuter = AREAS.union(Set("none")).oneOf()
    any { readForChange(c, a, newOuter), confirmChange(c), stutter }
  }
  action step = stepAsAgreed

  // 確定する時に、たどり直さない。
  action confirmChangeStale(c: str): bool = {
    nondet x = pending.get(c).oneOf()
    all {
      outer' = outer.set(x._1, x._2),
      pending' = pending.set(c, Set()),
    }
  }
  action stepStale = {
    nondet c = CHANGES.oneOf()
    nondet a = AREAS.oneOf()
    nondet newOuter = AREAS.union(Set("none")).oneOf()
    any { readForChange(c, a, newOuter), confirmChangeStale(c), stutter }
  }
  // 読む時に、たどらない。
  action readForChangeUnchecked(c: str, a: str, newOuter: str): bool = all {
    pending.get(c) == Set(),
    pending' = pending.set(c, Set((a, newOuter))), outer' = outer,
  }
  action stepNoReadCheck = {
    nondet c = CHANGES.oneOf()
    nondet a = AREAS.oneOf()
    nondet newOuter = AREAS.union(Set("none")).oneOf()
    any { readForChangeUnchecked(c, a, newOuter), confirmChange(c), stutter }
  }

  val everyAreaReachesOutside = AREAS.forall(a => reachesOutside(outer, a))
}
