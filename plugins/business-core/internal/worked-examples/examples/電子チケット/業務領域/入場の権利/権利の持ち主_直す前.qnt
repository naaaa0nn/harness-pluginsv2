// 権利を譲ることと、名簿に載せることが重なっても、持ち主が一人に決まるか（直す前）。
// 数と捨てたものは「権利の持ち主.qnt」と同じである。決め方だけが違う二つの案を並べる。
//
//   quint run "権利の持ち主_直す前.qnt" --step=stepShowTicket --invariant=oneHolder
//     → 違反。同じ QR を渡すだけで譲れると、受け取った人が何人でも生まれる。
//   quint run "権利の持ち主_直す前.qnt" --step=stepTakeAfterList --invariant=listMatchesHolder
//     → 違反。名簿を配った後も譲れると、受け取った人が、入口で断られる。
//   quint run "権利の持ち主_直す前.qnt" --step=stepTakeAfterList --invariant=oneHolder
//     → 違反なし。持ち主が一人であることだけを見ていると、入口の名簿との食い違いに気づけない。
module right_holder_before {
  pure val PEOPLE: Set[str] = Set("a", "b", "c")
  var state: str
  var holder: str
  var believes: Set[str]
  var listedHolder: str

  action init = all { state' = "inHand", holder' = "a", believes' = Set("a"), listedHolder' = "" }
  action list = all { listedHolder == "", listedHolder' = holder, state' = state, holder' = holder, believes' = believes }

  // 案1：持ち主が QR を渡す。渡したことを、誰も確かめない。
  action showTicket(p: str): bool = all {
    p != holder, believes' = believes.union(Set(p)), state' = state, holder' = holder, listedHolder' = listedHolder,
  }
  // 案2：名簿に載せても、譲ることを止めない。
  action offer = all { state == "inHand", state' = "offered", holder' = holder, believes' = believes, listedHolder' = listedHolder }
  action take(p: str): bool = all {
    state == "offered", p != holder, state' = "inHand", holder' = p,
    believes' = believes.exclude(Set(holder)).union(Set(p)), listedHolder' = listedHolder,
  }

  action step = stepShowTicket
  action stepShowTicket = { nondet p = PEOPLE.oneOf() any { showTicket(p), list } }
  action stepTakeAfterList = { nondet p = PEOPLE.oneOf() any { offer, take(p), list } }

  val oneHolder = believes == Set(holder)
  val listMatchesHolder = listedHolder != "" implies listedHolder == holder
}
