// 権利を譲ることと、発券することが重なっても、持ち主が一人に決まり、発券した人がそのまま使えるか（直す前）。
// 数と捨てたものは「権利の持ち主.qnt」と同じである。決め方だけが違う三つの案を並べる。
//
//   quint run "権利の持ち主_直す前.qnt" --step=stepShowTicket --invariant=oneHolder
//     → 違反。券を写して渡すだけで譲れると、受け取った人が何人でも生まれる。
//   quint run "権利の持ち主_直す前.qnt" --step=stepTakeAfterIssue --invariant=ticketIsHolders
//     → 違反。発券した後も譲れると、譲った人の手元に、入れる券が残る。
//   quint run "権利の持ち主_直す前.qnt" --step=stepTakeAfterIssue --invariant=oneHolder
//     → 違反なし。持ち主が一人であることだけを見ていると、手元に残った券に気づけない。
//   quint run "権利の持ち主_直す前.qnt" --step=stepTrustPhone --invariant=ticketIsHolders
//     → 違反。発券の後は譲れないと決めても、発券したかを持ち主の端末に尋ねると、偽って譲れる。
module right_holder_before {
  pure val PEOPLE: Set[str] = Set("a", "b", "c")
  var state: str
  var holder: str
  var believes: Set[str]
  var hasTicket: Set[str]

  action init = all { state' = "before", holder' = "a", believes' = Set("a"), hasTicket' = Set() }
  action issue = all { hasTicket == Set(), hasTicket' = Set(holder), state' = state, holder' = holder, believes' = believes }

  // 案1：持ち主が券を写して渡す。渡したことを、誰も確かめない。
  action showTicket(p: str): bool = all {
    hasTicket != Set(), p != holder, believes' = believes.union(Set(p)), hasTicket' = hasTicket.union(Set(p)), state' = state, holder' = holder,
  }
  // 案2：発券しても、譲ることを止めない。
  action offer = all { state == "before", state' = "offered", holder' = holder, believes' = believes, hasTicket' = hasTicket }
  action take(p: str): bool = all {
    state == "offered", p != holder, state' = "before", holder' = p,
    believes' = believes.exclude(Set(holder)).union(Set(p)), hasTicket' = hasTicket,
  }

  action step = stepShowTicket
  action stepShowTicket = { nondet p = PEOPLE.oneOf() any { showTicket(p), issue } }
  action stepTakeAfterIssue = { nondet p = PEOPLE.oneOf() any { offer, take(p), issue } }

  // 案3：発券の前にだけ譲れることにする。ただし、発券の前かどうかは、持ち主の端末が示す値で決める。
  action stepTrustPhone = {
    nondet p = PEOPLE.oneOf()
    nondet says = Set("before", "issued").oneOf()
    any { all { says == "before", offer }, take(p), issue }
  }

  val oneHolder = believes == Set(holder)
  val ticketIsHolders = hasTicket.subseteq(Set(holder))
}
