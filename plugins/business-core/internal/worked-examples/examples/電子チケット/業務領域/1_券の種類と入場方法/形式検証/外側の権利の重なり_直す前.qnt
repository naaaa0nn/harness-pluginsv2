// 売り始めること、外側のエリアを変えること、種類の中身を変えることが重なっても、売る種類に外側の権利があるか（直す前）。
// 確かめる決まり、性質、捨てたものは「外側の権利の重なり.qnt」と同じである。そこから、条件を一つずつ外した形を並べる。
//
//   quint run "外側の権利の重なり_直す前.qnt" --step=stepStaleRights --invariant=kindsOnSaleHaveOuterRights
//     → 違反。BDD-EVENT-SETTINGS-013 の重なりで、外側が無いと読んだ中身の変更が、外側が付いて売り始めた後に確定し、会場の権利の無い券を売る。
//   quint run "外側の権利の重なり_直す前.qnt" --step=stepStartIgnoresOuter --invariant=kindsOnSaleHaveOuterRights
//     → 違反。売り始めが外側は無いと読んだ後に外側が付くと、会場の権利の無い券を売り始める。
//   quint verify "外側の権利の重なり_直す前.qnt" --backend=tlc --step=stepStartIgnoresRights --invariants kindsOnSaleHaveOuterRights
//     → 違反。外側がいったん無くなり、その間に会場の権利を外し、外側が戻ると、外側は読んだ時と同じなのに、権利が足りない。
//   quint run "外側の権利の重なり_直す前.qnt" --step=stepStartWithoutCheck --invariant=kindsOnSaleHaveOuterRights
//     → 違反。外側が付いて権利の足りなくなった種類を、そのまま売り始める。
//   quint run "外側の権利の重なり_直す前.qnt" --step=stepOuterAfterStart --invariant=kindsOnSaleHaveOuterRights
//     → 違反。売り始めた後に外側が付き、売っている種類に会場の権利が無い。
//   quint verify "外側の権利の重なり_直す前.qnt" --backend=tlc --step=stepNoReadCheck --invariants kindsOnSaleHaveOuterRights → 違反なし。確定する時に判定し直すので、読んだ時点の判定は、早く断る役目だけを持つ
module outer_rights_on_sale_before {
  pure val RIGHTS: Set[(str, int)] = tuples(Set("hall", "front"), Set(9, 10))

  // 前方エリアの外側が outer のとき、中身 r に、外側の権利がそろっているか。
  pure def complete(outer: str, r: Set[(str, int)]): bool =
    outer == "none" or Set(9, 10).forall(d => r.contains(("front", d)) implies r.contains(("hall", d)))

  type State = {
    onSale: bool,
    frontOuter: str,                             // 前方エリアの外側。"hall" か "none"
    rights: Set[(str, int)],                     // 種類の中身：(エリア, 使える日)
    changingOuter: Set[str],                     // 確定を待つ外側の変更
    changingRights: Set[Set[(str, int)]],        // 確定を待つ中身の変更
    starting: Set[(str, Set[(str, int)])],       // 確定を待つ売り始めが読んだ、外側と中身
  }
  var s: State

  action init = s' = {
    onSale: false, frontOuter: "none", rights: Set(("hall", 9), ("front", 9)),
    changingOuter: Set(), changingRights: Set(), starting: Set(),
  }
  action readForOuter(o: str): bool = all { not(s.onSale), s.changingOuter == Set(), s' = { ...s, changingOuter: Set(o) } }
  action confirmOuter = {
    nondet o = s.changingOuter.oneOf()
    s' = if (s.onSale) { ...s, changingOuter: Set() } else { ...s, frontOuter: o, changingOuter: Set() }
  }
  action readForRights(r: Set[(str, int)]): bool = all {
    r != Set(), complete(s.frontOuter, r), s.changingRights == Set(), s' = { ...s, changingRights: Set(r) },
  }
  // 確定の時点の外側で判定し直し、足りなければ拒む。
  action confirmRights = {
    nondet r = s.changingRights.oneOf()
    s' = if (complete(s.frontOuter, r)) { ...s, rights: r, changingRights: Set() } else { ...s, changingRights: Set() }
  }
  action readForStart = all {
    not(s.onSale), s.starting == Set(), complete(s.frontOuter, s.rights),
    s' = { ...s, starting: Set((s.frontOuter, s.rights)) },
  }
  // 読んだ中身か外側が変わっていれば拒む。
  action confirmStart = {
    nondet seen = s.starting.oneOf()
    s' = if (seen == (s.frontOuter, s.rights)) { ...s, onSale: true, starting: Set() } else { ...s, starting: Set() }
  }
  action stutter = s' = s
  action step = stepStaleRights

  // 案1：中身の変更を確定する時に、外側で判定し直さない。
  action confirmRightsStale = {
    nondet r = s.changingRights.oneOf()
    s' = { ...s, rights: r, changingRights: Set() }
  }
  action stepStaleRights = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRights(r), confirmRightsStale, readForStart, confirmStart, stutter }
  }
  // 案2：売り始めを確定する時に、読んだ外側のままかを確かめない。
  action confirmStartIgnoringOuter = {
    nondet seen = s.starting.oneOf()
    s' = if (seen._2 == s.rights) { ...s, onSale: true, starting: Set() } else { ...s, starting: Set() }
  }
  action stepStartIgnoresOuter = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRights(r), confirmRights, readForStart, confirmStartIgnoringOuter, stutter }
  }
  // 案3：売り始めを確定する時に、読んだ中身のままかを確かめない。
  action confirmStartIgnoringRights = {
    nondet seen = s.starting.oneOf()
    s' = if (seen._1 == s.frontOuter) { ...s, onSale: true, starting: Set() } else { ...s, starting: Set() }
  }
  action stepStartIgnoresRights = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRights(r), confirmRights, readForStart, confirmStartIgnoringRights, stutter }
  }
  // 案4：売り始めを読む時に、外側の権利がそろっているかを確かめない。
  action readForStartUnchecked = all {
    not(s.onSale), s.starting == Set(),
    s' = { ...s, starting: Set((s.frontOuter, s.rights)) },
  }
  action stepStartWithoutCheck = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRights(r), confirmRights, readForStartUnchecked, confirmStart, stutter }
  }
  // 案5：外側の変更を確定する時に、売り始めていないことを確かめない。
  action confirmOuterStale = {
    nondet o = s.changingOuter.oneOf()
    s' = { ...s, frontOuter: o, changingOuter: Set() }
  }
  action stepOuterAfterStart = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuterStale, readForRights(r), confirmRights, readForStart, confirmStart, stutter }
  }
  // 案6：中身の変更を読む時に、外側の権利がそろっているかを確かめない。
  action readForRightsUnchecked(r: Set[(str, int)]): bool = all {
    r != Set(), s.changingRights == Set(), s' = { ...s, changingRights: Set(r) },
  }
  action stepNoReadCheck = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRightsUnchecked(r), confirmRights, readForStart, confirmStart, stutter }
  }

  val kindsOnSaleHaveOuterRights = s.onSale implies complete(s.frontOuter, s.rights)
}
