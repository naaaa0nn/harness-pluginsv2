// 外側のエリアの変更が重なっても、外側をたどると、外側の無いエリアに着くか（直す前）。
// 確かめる決まり、性質、捨てたものは「外側のエリアの重なり.qnt」と同じである。そこから、条件を一つずつ外した形を並べる。
//
//   quint run "外側のエリアの重なり_直す前.qnt" --step=stepStale --invariant=everyAreaReachesOutside
//     → 違反。BDD-EVENT-SETTINGS-012 の重なりで、二つの変更がどちらも通り、外側が輪になる。
//   quint verify "外側のエリアの重なり_直す前.qnt" --backend=tlc --step=stepNoReadCheck --invariants everyAreaReachesOutside → 違反なし。確定する時に判定し直すので、読んだ時点の判定は、早く断る役目だけを持つ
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
  action step = stepStale

  // 案1：確定する時に、たどり直さない。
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
  // 案2：読む時に、たどらない。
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
