// 外側の権利の重なり.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module outer_rights_on_sale_before {
  pure val RIGHTS: Set[(str, int)] = tuples(Set("hall", "front"), Set(9, 10))

  // 前方エリアの外側が outer のとき、中身 r に、外側の権利がそろっているか。
  pure def complete(outer: str, r: Set[(str, int)]): bool =
    outer == "none" or Set(9, 10).forall(d => r.contains(("front", d)) implies r.contains(("hall", d)))

  type State = {
    onSale: bool,
    frontOuter: str,                             // 前方エリアの外側。"hall" か "none"
    rights: Set[(str, int)],                     // 種類の中身：(エリア, 使える日)。まだ決めていなければ Set()
    changingOuter: Set[str],                     // 確定を待つ外側の変更
    changingRights: Set[Set[(str, int)]],        // 確定を待つ中身の変更
    starting: Set[(str, Set[(str, int)])],       // 確定を待つ売り始めが読んだ、外側と中身
  }
  var s: State

  // まだ決めていない種類か、もう決めた種類かから始める。
  action init = { nondet r = Set(Set(), Set(("hall", 9), ("front", 9))).oneOf() initWith(r) }
  action initWith(r: Set[(str, int)]): bool = s' = {
    onSale: false, frontOuter: "none", rights: r,
    changingOuter: Set(), changingRights: Set(), starting: Set(),
  }
  action readForOuter(o: str): bool = all { not(s.onSale), s.changingOuter == Set(), s' = { ...s, changingOuter: Set(o) } }
  action confirmOuter = {
    nondet o = s.changingOuter.oneOf()
    s' = if (s.onSale) { ...s, changingOuter: Set() } else { ...s, frontOuter: o, changingOuter: Set() }
  }
  action readForRights(r: Set[(str, int)]): bool = all {
    r != Set(), complete(s.frontOuter, r), not(s.onSale) or s.rights == Set(), s.changingRights == Set(), s' = { ...s, changingRights: Set(r) },
  }
  // 確定の時点の外側で判定し直し、足りなければ拒む。もう決めた種類は、売り始めていれば拒む。新しい種類は、売り始めた後でも決められる。
  action confirmRights = {
    nondet r = s.changingRights.oneOf()
    s' = if (complete(s.frontOuter, r) and (not(s.onSale) or s.rights == Set())) { ...s, rights: r, changingRights: Set() } else { ...s, changingRights: Set() }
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
  // 今の決まりのまま。
  action stepAsAgreed = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRights(r), confirmRights, readForStart, confirmStart, stutter }
  }
  action step = stepAsAgreed

  // 中身の変更を確定する時に、外側で判定し直さない。
  action confirmRightsStale = {
    nondet r = s.changingRights.oneOf()
    s' = if (not(s.onSale) or s.rights == Set()) { ...s, rights: r, changingRights: Set() } else { ...s, changingRights: Set() }
  }
  action stepStaleRights = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRights(r), confirmRightsStale, readForStart, confirmStart, stutter }
  }
  // 売り始めを確定する時に、読んだ外側のままかを確かめない。
  action confirmStartIgnoringOuter = {
    nondet seen = s.starting.oneOf()
    s' = if (seen._2 == s.rights) { ...s, onSale: true, starting: Set() } else { ...s, starting: Set() }
  }
  action stepStartIgnoresOuter = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRights(r), confirmRights, readForStart, confirmStartIgnoringOuter, stutter }
  }
  // 売り始めを確定する時に、読んだ中身のままかを確かめない。
  action confirmStartIgnoringRights = {
    nondet seen = s.starting.oneOf()
    s' = if (seen._1 == s.frontOuter) { ...s, onSale: true, starting: Set() } else { ...s, starting: Set() }
  }
  action stepStartIgnoresRights = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRights(r), confirmRights, readForStart, confirmStartIgnoringRights, stutter }
  }
  // 売り始めを読む時に、外側の権利がそろっているかを確かめない。
  action readForStartUnchecked = all {
    not(s.onSale), s.starting == Set(),
    s' = { ...s, starting: Set((s.frontOuter, s.rights)) },
  }
  action stepStartWithoutCheck = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRights(r), confirmRights, readForStartUnchecked, confirmStart, stutter }
  }
  // 外側の変更を確定する時に、売り始めていないことを確かめない。
  action confirmOuterStale = {
    nondet o = s.changingOuter.oneOf()
    s' = { ...s, frontOuter: o, changingOuter: Set() }
  }
  action stepOuterAfterStart = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuterStale, readForRights(r), confirmRights, readForStart, confirmStart, stutter }
  }
  // 中身の変更を読む時に、外側の権利がそろっているかを確かめない。
  action readForRightsUnchecked(r: Set[(str, int)]): bool = all {
    r != Set(), not(s.onSale) or s.rights == Set(), s.changingRights == Set(), s' = { ...s, changingRights: Set(r) },
  }
  action stepNoReadCheck = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRightsUnchecked(r), confirmRights, readForStart, confirmStart, stutter }
  }

  val kindsOnSaleHaveOuterRights = s.onSale implies complete(s.frontOuter, s.rights)
}
