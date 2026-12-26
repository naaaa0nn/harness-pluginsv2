// 権利を譲ることと、発券することが重なっても、持ち主が一人に決まり、発券した人がそのまま使えるか（直した後）。
// 確かめる決まり：譲渡と発券の業務知識「権利を譲りに出す」「権利を受け取る」「譲るのを取り下げる」「発券する」「不正な転売と決める」「持ち主の端末が求めること」。
//
// 捨てたもの：値段、回数、ほかの権利。権利は一つ、人は三人である。
// 持ち主の端末は、発券の前とも、発券したとも示せる。本当かどうかを問わず、両方を試す。
// believes は、自分が持ち主だと伝えられている人の集まりである。hasTicket は、入れる券を手元に持つ人の集まりである。
//
//   oneHolder        自分のものだと伝えられている人は、いつも一人で、持ち主と同じである
//   ticketIsHolders  入れる券を持つ人は、いまの持ち主だけである
//
//   quint verify "権利の持ち主.qnt" --backend=tlc --invariants oneHolder ticketIsHolders → 違反なし
//   quint test "権利の持ち主.qnt"                                                      → 前件に届く例
module right_holder {
  pure val PEOPLE: Set[str] = Set("a", "b", "c")
  var state: str            // "before"、"offered"、"issued"、"withdrawn"
  var holder: str
  var believes: Set[str]
  var hasTicket: Set[str]

  action init = all { state' = "before", holder' = "a", believes' = Set("a"), hasTicket' = Set() }
  action keepHolder = all { holder' = holder, believes' = believes, hasTicket' = hasTicket }

  // 端末が示した says は、受け取っても使わない。発券の前かは、主催者の側の記録 state だけで決める。
  action offer(says: str): bool = all { state == "before", state' = "offered", keepHolder }
  action takeBack = all { state == "offered", state' = "before", keepHolder }
  // 受け取るその時に、まだ譲りに出しているかを確かめ、持ち主を一度に替える。
  action take(p: str): bool = all {
    state == "offered", p != holder,
    state' = "before", holder' = p, believes' = believes.exclude(Set(holder)).union(Set(p)), hasTicket' = hasTicket,
  }
  action issue = all { state == "before", state' = "issued", hasTicket' = Set(holder), holder' = holder, believes' = believes }
  // 期限には、譲りに出していても、取り下げて発券する。
  action issueAtDeadline = all {
    Set("before", "offered").contains(state), state' = "issued", hasTicket' = Set(holder), holder' = holder, believes' = believes,
  }
  // 不正な転売と決めたのは、a が出した一件である。もう a のものでなければ、取り上げない。
  action withdraw = all {
    Set("before", "offered").contains(state), holder == "a",
    state' = "withdrawn", keepHolder,
  }

  action step = {
    nondet p = PEOPLE.oneOf()
    nondet says = Set("before", "issued").oneOf()
    any { offer(says), takeBack, take(p), issue, issueAtDeadline, withdraw }
  }

  val oneHolder = believes == Set(holder)
  val ticketIsHolders = hasTicket.subseteq(Set(holder)) and (state == "issued") == (hasTicket != Set())

  // 前件に届く例
  // 受け取った人が、もう一度譲る。
  run handedOnTwiceTest =
    init.then(offer("before")).then(take("b")).then(offer("before")).then(take("c")).then(issue).expect(holder == "c" and hasTicket == Set("c"))
  // 譲りに出したまま、発券の期限になる。その後の受け取りは成り立たない。
  run issuedWhileOfferedTest = init.then(offer("before")).then(issueAtDeadline).expect(hasTicket == Set("a")).then(take("b")).fail()
  // 端末が発券の前と示しても、発券した権利は譲りに出せず、取り上げられもしない。
  run nothingAfterIssueTest = init.then(issue).then(any { offer("before"), withdraw }).fail()
  // 受け取った人の権利は、前の持ち主の不正では取り上げない。
  run innocentReceiverTest = init.then(offer("before")).then(take("b")).then(withdraw).fail()
}
