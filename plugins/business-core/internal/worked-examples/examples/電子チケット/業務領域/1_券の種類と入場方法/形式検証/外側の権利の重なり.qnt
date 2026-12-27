// 売り始めること、外側のエリアを変えること、種類の中身を変えることが重なっても、売る種類に外側の権利があるか。
// 決まりと性質：
//   券の種類の業務知識「状態不変条件1」、永続化の業務制約「外側のエリアは循環せず、売る種類には外側の権利がある」、
//   BDD-EVENT-SETTINGS-009、013、永続化「操作が重なったとき」 → kindsOnSaleHaveOuterRights
//
// 三つの操作を、どれも「読む」と「確定する」の二歩に分ける。
// 売り始めは、読んだ中身と外側が変わっていれば拒む。外側の変更は、売り始めていれば拒む。
// 種類の中身を決めることと変えることは、確定の時点の外側で判定し直す。売り始めた後に決められるのは、新しい種類だけである。
//
// 写さないもの：回数と値段（中身の変更は、使える日を増やす変更で代表させる）、三段以上の重なり（「外側の権利の形.als」で調べる）。
// エリアは会場（hall）と前方エリア（front）の二つ、日は二日、種類は一つ、重なる操作は、それぞれ一件である。
// 売り始める前は、外側を変えた後に、権利の足りない種類が残ってよい。中身を直すまで売れないだけだからである。
//
//   kindsOnSaleHaveOuterRights 売り始めた後は、前方エリアを使えるどの日にも、その外側のエリアの権利が入っている
module outer_rights_on_sale {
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
  action step = {
    nondet o = Set("none", "hall").oneOf()
    nondet r = RIGHTS.powerset().oneOf()
    any { readForOuter(o), confirmOuter, readForRights(r), confirmRights, readForStart, confirmStart, stutter }
  }

  val kindsOnSaleHaveOuterRights = s.onSale implies complete(s.frontOuter, s.rights)

  // 前件に届く例
  // 売り始めが読んだ後に外側が変わると、売り始めは拒まれる。
  run outerChangedBeforeStartTest =
    initWith(Set(("hall", 9), ("front", 9))).then(readForOuter("hall")).then(readForStart).then(confirmOuter).then(confirmStart)
      .expect(not(s.onSale) and s.frontOuter == "hall" and s.starting == Set())
  // 売り始めが読んだ後に中身が変わると、変えた後の権利が足りていても、売り始めは拒まれる。読み直せば売り始められる。
  run rightsChangedBeforeStartTest =
    initWith(Set(("hall", 9), ("front", 9))).then(readForStart).then(readForRights(Set(("hall", 9), ("hall", 10), ("front", 9)))).then(confirmRights)
      .then(confirmStart).expect(not(s.onSale) and s.starting == Set())
      .then(readForStart).then(confirmStart).expect(s.onSale)
  // BDD-EVENT-SETTINGS-013：外側が無いと読んだ中身の変更は、外側が付いた後には拒まれる。
  run rightsConfirmLastTest =
    initWith(Set(("hall", 9), ("front", 9))).then(readForRights(Set(("front", 9)))).then(readForOuter("hall")).then(confirmOuter).then(confirmRights)
      .expect(s.rights == Set(("hall", 9), ("front", 9)))
  // 新しい種類を決める操作が読んだ後に、外側が付いて売り始めても、権利の足りない種類は生まれない。
  run newKindLastTest =
    initWith(Set()).then(readForRights(Set(("front", 9)))).then(readForOuter("hall")).then(confirmOuter)
      .then(readForStart).then(confirmStart).then(confirmRights).expect(s.onSale and s.rights == Set())
      .then(readForRights(Set(("hall", 9), ("front", 9)))).then(confirmRights).expect(s.rights != Set())
  // 外側が変わって権利が足りなくなった種類は、中身を直すまで売れない。直せば売れる。
  run notReadyTest =
    initWith(Set(("hall", 9), ("front", 9))).then(readForRights(Set(("front", 9)))).then(confirmRights).then(readForOuter("hall")).then(confirmOuter)
      .then(readForStart).fail()
  run fixedThenSoldTest =
    initWith(Set(("hall", 9), ("front", 9))).then(readForRights(Set(("front", 9)))).then(confirmRights).then(readForOuter("hall")).then(confirmOuter)
      .then(readForRights(Set(("hall", 9), ("front", 9)))).then(confirmRights)
      .then(readForStart).then(confirmStart).expect(s.onSale)
  // BDD-EVENT-SETTINGS-009：外側があれば、前方エリアだけの中身は、読んだ時点で拒まれる。
  run frontOnlyTest = initWith(Set(("hall", 9), ("front", 9))).then(readForOuter("hall")).then(confirmOuter).then(readForRights(Set(("front", 9)))).fail()
}
