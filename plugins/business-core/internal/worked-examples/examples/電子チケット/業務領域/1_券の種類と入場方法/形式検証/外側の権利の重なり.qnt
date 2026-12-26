// 売り始めること、外側のエリアを変えること、種類の中身を変えることが重なっても、売る種類に外側の権利があるか（直した後）。
// 確かめる決まりと性質：
//   券の種類の業務知識「状態不変条件2」、永続化の業務制約「外側のエリアは循環せず、売る種類には外側の権利がある」、
//   BDD-EVENT-SETTINGS-009、013、016 → kindsOnSaleHaveOuterRights
//
// 三つの操作を、どれも「読む」と「確定する」の二歩に分ける。
// 売り始めは、読んだ中身と外側が変わっていれば拒む。外側の変更は、売り始めていれば拒む（BDD-EVENT-SETTINGS-006）。
// 種類の中身の変更は、確定の時点の外側で判定し直す。
//
// 捨てたもの：回数と値段（BDD-EVENT-SETTINGS-016 の中身の変更は、使える日を増やす変更で代表させる）、三段以上の重なり（「外側の権利の形.als」で調べる）。
// エリアは会場（hall）と前方エリア（front）の二つ、日は二日、種類は一つ、重なる操作は、それぞれ一件である。
// 売り始める前は、外側を変えた後に、権利の足りない種類が残ってよい。中身を直すまで売れないだけだからである。
//
//   kindsOnSaleHaveOuterRights 売り始めた後は、前方エリアを使えるどの日にも、その外側のエリアの権利が入っている
//
//   quint verify "外側の権利の重なり.qnt" --backend=tlc --invariants kindsOnSaleHaveOuterRights → 違反なし
//   quint test "外側の権利の重なり.qnt" → 前件に届く例
module outer_rights_on_sale {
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
  action step = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRights(r), confirmRights, readForStart, confirmStart, stutter }
  }

  val kindsOnSaleHaveOuterRights = s.onSale implies complete(s.frontOuter, s.rights)

  // 前件に届く例
  // 売り始めが読んだ後に外側が変わると、売り始めは拒まれる。
  run outerChangedBeforeStartTest =
    init.then(readForOuter("hall")).then(readForStart).then(confirmOuter).then(confirmStart)
      .expect(not(s.onSale) and s.frontOuter == "hall" and s.starting == Set())
  // BDD-EVENT-SETTINGS-016：売り始めが読んだ後に中身が変わると、変えた後の権利が足りていても、売り始めは拒まれる。読み直せば売り始められる。
  run rightsChangedBeforeStartTest =
    init.then(readForStart).then(readForRights(Set(("hall", 9), ("hall", 10), ("front", 9)))).then(confirmRights)
      .then(confirmStart).expect(not(s.onSale) and s.starting == Set())
      .then(readForStart).then(confirmStart).expect(s.onSale)
  // BDD-EVENT-SETTINGS-013：外側が無いと読んだ中身の変更は、外側が付いて売り始めた後には拒まれる。
  run rightsConfirmLastTest =
    init.then(readForRights(Set(("front", 9)))).then(readForOuter("hall")).then(confirmOuter)
      .then(readForStart).then(confirmStart).then(confirmRights)
      .expect(s.onSale and s.rights == Set(("hall", 9), ("front", 9)))
  // 外側が変わって権利が足りなくなった種類は、中身を直すまで売れない。直せば売れる。
  run notReadyTest =
    init.then(readForRights(Set(("front", 9)))).then(confirmRights).then(readForOuter("hall")).then(confirmOuter)
      .then(readForStart).fail()
  run fixedThenSoldTest =
    init.then(readForRights(Set(("front", 9)))).then(confirmRights).then(readForOuter("hall")).then(confirmOuter)
      .then(readForRights(Set(("hall", 9), ("front", 9)))).then(confirmRights)
      .then(readForStart).then(confirmStart).expect(s.onSale)
  // BDD-EVENT-SETTINGS-009：外側があれば、前方エリアだけの中身は、読んだ時点で拒まれる。
  run frontOnlyTest = init.then(readForOuter("hall")).then(confirmOuter).then(readForRights(Set(("front", 9)))).fail()
}
