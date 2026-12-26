// 譲渡、リセール、発券が重なっても、途中で止まっても、券の持ち主が一人に決まり、発券した人がそのまま使えるか（直す前）。
// 数と捨てたものは「券の持ち主.qnt」と同じである。決め方だけが違う七つの案を並べる。
// 案1、4、5、6 は状態不変条件1、案2、3 は状態不変条件2、案7 は遷移制約を取り違えた形である。
//
//   quint run "券の持ち主_直す前.qnt" --step=stepShowTicket --invariant=oneHolder
//     → 違反。券を写して渡すだけで譲れると、受け取った人が何人でも生まれる。
//   quint run "券の持ち主_直す前.qnt" --step=stepTakeAfterIssue --invariant=ticketIsHolders
//     → 違反。発券した後も譲れると、譲った人の手元に、入れる券が残る。
//   quint run "券の持ち主_直す前.qnt" --step=stepTakeAfterIssue --invariant=oneHolder
//     → 違反なし。持ち主が一人であることだけを見ていると、手元に残った券に気づけない。
//   quint run "券の持ち主_直す前.qnt" --step=stepTrustPhone --invariant=ticketIsHolders
//     → 違反。発券の後は譲れないと決めても、発券したかを持ち主の端末に尋ねると、偽って譲れる。
//   quint run "券の持ち主_直す前.qnt" --step=stepEachRight --invariant=oneHolder
//     → 違反。権利ごとに持ち主を替えると、途中で止まった時に、会場と前方エリアが別の人のものになる。
//   quint run "券の持ち主_直す前.qnt" --step=stepReleaseFirst --invariant=oneHolder
//     → 違反。先に譲る人から外すと、途中で止まった時に、誰のものでもなくなる。
//   quint run "券の持ち主_直す前.qnt" --step=stepBothWays --invariant=neverTaken
//     → 違反。譲渡とリセールを別々に残すと、譲渡で受け取った人の券が、前に出したリセールで売れてしまう。
//   quint run "券の持ち主_直す前.qnt" --step=stepSwitchDirectly --invariant=neverSkips
//     → 違反。取り下げずに出し方を替えられると、受け取れると思って待つ相手がいるまま、券がリセールに出る。
module ticket_holder_before {
  pure val PEOPLE: Set[str] = Set("a", "b", "c")
  pure val RIGHTS: Set[str] = Set("grounds", "front")
  var state: str
  var rightHolder: str -> str  // 権利ごとの持ち主。"" は、誰のものでもない
  var believes: Set[str]
  var hasTicket: Set[str]
  var giving: bool             // 案6だけが使う
  var sellingBy: str           // 案6だけが使う。リセールに出した人。無ければ ""
  var taken: bool              // 自分では出していない人から、券が移った
  var was: str                 // 一つ前の券の状態

  def holder: str = rightHolder.get("grounds")
  action init = all { state' = "before", rightHolder' = RIGHTS.mapBy(_ => "a"), believes' = Set("a"), hasTicket' = Set(), giving' = false, sellingBy' = "", taken' = false, was' = "before" }
  action keepNew(g: bool, s: str, x: bool): bool = all { giving' = g, sellingBy' = s, taken' = x, was' = state }
  action same = keepNew(giving, sellingBy, taken)
  action issue = all { hasTicket == Set(), hasTicket' = Set(holder), state' = state, rightHolder' = rightHolder, believes' = believes, same }

  // 案1：持ち主が券を写して渡す。渡したことを、誰も確かめない。
  action showTicket(p: str): bool = all {
    hasTicket != Set(), p != holder, believes' = believes.union(Set(p)), hasTicket' = hasTicket.union(Set(p)), state' = state, rightHolder' = rightHolder, same,
  }
  // 案2：発券しても、譲ることを止めない。
  action offer = all { state == "before", state' = "offered", rightHolder' = rightHolder, believes' = believes, hasTicket' = hasTicket, same }
  action take(p: str): bool = all {
    state == "offered", p != holder, state' = "before", rightHolder' = RIGHTS.mapBy(_ => p),
    believes' = believes.exclude(Set(holder)).union(Set(p)), hasTicket' = hasTicket, same,
  }
  // 案4：権利を一つずつ、受け取る人のものにする。
  action takeRight(r: str, p: str): bool = all {
    state == "offered", p != rightHolder.get(r), rightHolder' = rightHolder.set(r, p),
    believes' = RIGHTS.map(x => if (x == r) p else rightHolder.get(x)), state' = state, hasTicket' = hasTicket, same,
  }
  // 案5：先に譲る人から外し、後から受け取る人のものにする。
  action release = all { state == "offered", state' = "released", rightHolder' = RIGHTS.mapBy(_ => ""), believes' = Set(), hasTicket' = hasTicket, same }
  action attach(p: str): bool = all { state == "released", state' = "before", rightHolder' = RIGHTS.mapBy(_ => p), believes' = Set(p), hasTicket' = hasTicket, same }
  // 案6：譲渡とリセールを、別々の記録にする。片方が成立しても、もう片方は残る。
  action giveApart = all { not(giving), keepNew(true, sellingBy, taken), keepTicket }
  action sellApart = all { sellingBy == "", keepNew(giving, holder, taken), keepTicket }
  action keepTicket = all { state' = state, rightHolder' = rightHolder, believes' = believes, hasTicket' = hasTicket }
  action moveTo(p: str): bool = all { p != holder, state' = state, rightHolder' = RIGHTS.mapBy(_ => p), believes' = Set(p), hasTicket' = hasTicket }
  action receiveApart(p: str): bool = all { giving, moveTo(p), keepNew(false, sellingBy, taken) }
  action buyApart(p: str): bool = all { sellingBy != "", moveTo(p), keepNew(giving, "", taken or sellingBy != holder) }

  // 案7：譲渡を申し出たまま、取り下げずにリセールへ替える。
  action switchToSell = all { state == "offered", state' = "selling", rightHolder' = rightHolder, believes' = believes, hasTicket' = hasTicket, same }

  action step = stepShowTicket
  action stepShowTicket = { nondet p = PEOPLE.oneOf() any { showTicket(p), issue } }
  action stepTakeAfterIssue = { nondet p = PEOPLE.oneOf() any { offer, take(p), issue } }
  // 案3：発券の前にだけ譲れることにする。ただし、発券の前かどうかは、持ち主の端末が示す値で決める。
  action stepTrustPhone = {
    nondet p = PEOPLE.oneOf()
    nondet says = Set("before", "issued").oneOf()
    any { all { says == "before", offer }, take(p), issue }
  }
  action stepEachRight = {
    nondet p = PEOPLE.oneOf()
    nondet r = RIGHTS.oneOf()
    any { offer, takeRight(r, p) }
  }
  action stepReleaseFirst = { nondet p = PEOPLE.oneOf() any { offer, release, attach(p) } }
  action stepBothWays = { nondet p = PEOPLE.oneOf() any { giveApart, sellApart, receiveApart(p), buyApart(p) } }

  action stepSwitchDirectly = { nondet p = PEOPLE.oneOf() any { offer, take(p), switchToSell } }

  val oneHolder = PEOPLE.exists(p => RIGHTS.forall(r => rightHolder.get(r) == p) and believes == Set(p))
  val ticketIsHolders = hasTicket.subseteq(Set(holder))
  val neverTaken = not(taken)
  val neverSkips = not(was == "offered" and state == "selling")
}
