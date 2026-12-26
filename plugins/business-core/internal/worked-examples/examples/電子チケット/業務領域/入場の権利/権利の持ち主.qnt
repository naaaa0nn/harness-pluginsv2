// 権利を譲ることと、名簿に載せることが重なっても、持ち主が一人に決まるか（直した後）。
// 確かめる決まり：入場の権利の業務知識「権利を譲りに出す」「権利を受け取る」「譲るのを取り下げる」「名簿に載せる」「その日を締める」。
//
// 捨てたもの：値段、残りの回数、券、ほかの権利。権利は一つ、人は三人である。
// believes は、自分が持ち主だと伝えられている人の集まりである。名簿の持ち主は listedHolder に写す。
//
//   oneHolder        自分のものだと伝えられている人は、いつも一人で、持ち主と同じである
//   listMatchesHolder 入口に預けている間、名簿の人は、持ち主と同じである
//
//   quint verify "権利の持ち主.qnt" --backend=tlc --invariants oneHolder listMatchesHolder → 違反なし
//   quint test "権利の持ち主.qnt"                                                         → 前件に届く例
module right_holder {
  pure val PEOPLE: Set[str] = Set("a", "b", "c")
  var state: str            // "inHand"、"offered"、"atGate"
  var holder: str
  var believes: Set[str]
  var listedHolder: str     // 名簿の人。載っていなければ ""

  action init = all { state' = "inHand", holder' = "a", believes' = Set("a"), listedHolder' = "" }
  action keepHolder = all { holder' = holder, believes' = believes }

  action offer = all { state == "inHand", state' = "offered", keepHolder, listedHolder' = listedHolder }
  action withdraw = all { state == "offered", state' = "inHand", keepHolder, listedHolder' = listedHolder }
  // 受け取るその時に、まだ譲りに出しているかを確かめ、持ち主を一度に替える。
  action take(p: str): bool = all {
    state == "offered", p != holder,
    state' = "inHand", holder' = p, believes' = believes.exclude(Set(holder)).union(Set(p)), listedHolder' = listedHolder,
  }
  // 譲りに出していても、取り下げて載せる。
  action list = all { state != "atGate", state' = "atGate", listedHolder' = holder, keepHolder }
  action closeDay = all { state == "atGate", state' = "inHand", listedHolder' = "", keepHolder }

  action step = {
    nondet p = PEOPLE.oneOf()
    any { offer, withdraw, take(p), list, closeDay }
  }

  val oneHolder = believes == Set(holder)
  val listMatchesHolder = state == "atGate" implies listedHolder == holder

  // 前件に届く例
  // 受け取った人が、もう一度譲る。
  run handedOnTwiceTest =
    init.then(offer).then(take("b")).then(offer).then(take("c")).then(list)
      .expect(holder == "c" and listedHolder == "c")
  // 譲りに出したまま、名簿の時刻になる。
  run listedWhileOfferedTest = init.then(offer).then(list).expect(state == "atGate" and listedHolder == "a")
  // 名簿に載った後の受け取りは、成り立たない。
  run tooLateToTakeTest = init.then(offer).then(list).then(take("b")).fail()
  // その日を締めた後は、また譲れる。
  run offeredAfterCloseTest = init.then(list).then(closeDay).then(offer).then(take("b")).expect(holder == "b")
}
