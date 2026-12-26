// 券を譲ることと、発券することが重なっても、途中で止まっても、券の持ち主が一人に決まり、発券した人がそのまま使えるか（直した後）。
// 確かめる決まり：譲渡と発券の業務知識「券を譲りに出す」「券を受け取る」「譲るのを取り下げる」「発券する」「不正な転売と決める」「持ち主の端末が求めること」。
//
// 捨てたもの：値段、回数、ほかの券。券は一枚で、中の権利は二つ、人は三人である。
// 受け取りは、求めてから成立するまでに間がある。その間に、ほかの人が受け取ることも、取り下げも、発券も起き、そのまま止まることもある。
// 持ち主の端末は、発券の前とも、発券したとも示せる。本当かどうかを問わず、両方を試す。
// 中の権利は、持ち主を持たない。誰のものかは、券の持ち主で決まる。
// believes は、自分が持ち主だと伝えられている人の集まりである。hasTicket は、入れる券を手元に持つ人の集まりである。
//
//   oneHolder        券の持ち主は、いつも一人で、中のどの権利もその人のものであり、自分のものだと伝えられている人とも同じである
//   ticketIsHolders  入れる券を持つ人は、いまの持ち主だけである
//
//   quint verify "券の持ち主.qnt" --backend=tlc --invariants oneHolder ticketIsHolders → 違反なし
//   quint test "券の持ち主.qnt"                                                      → 前件に届く例
module ticket_holder {
  pure val PEOPLE: Set[str] = Set("a", "b", "c")
  pure val RIGHTS: Set[str] = Set("grounds", "front")
  var state: str            // "before"、"offered"、"issued"、"withdrawn"
  var holder: str
  var asking: Set[str]      // 受け取りを求めて、まだ成立していない人
  var believes: Set[str]
  var hasTicket: Set[str]

  def rightHolder(r: str): str = holder

  action init = all { state' = "before", holder' = "a", asking' = Set(), believes' = Set("a"), hasTicket' = Set() }
  action keepHolder = all { holder' = holder, asking' = asking, believes' = believes, hasTicket' = hasTicket }

  // 端末が示した says は、受け取っても使わない。発券の前かは、主催者の側の記録 state だけで決める。
  action offer(says: str): bool = all { state == "before", state' = "offered", keepHolder }
  action takeBack = all { state == "offered", state' = "before", keepHolder }
  action ask(p: str): bool = all {
    state == "offered", p != holder, asking' = asking.union(Set(p)),
    state' = state, holder' = holder, believes' = believes, hasTicket' = hasTicket,
  }
  // 途中で止まる。持ち主には、何も起きない。
  action giveUp(p: str): bool = all {
    asking.contains(p), asking' = asking.exclude(Set(p)), state' = state, holder' = holder, believes' = believes, hasTicket' = hasTicket,
  }
  // 成立するその時に、まだ譲りに出しているかを確かめ、券の持ち主を一度に替える。
  action take(p: str): bool = all {
    asking.contains(p), state == "offered", p != holder,
    state' = "before", holder' = p, asking' = asking.exclude(Set(p)), believes' = believes.exclude(Set(holder)).union(Set(p)), hasTicket' = hasTicket,
  }
  action issue = all { state == "before", state' = "issued", hasTicket' = Set(holder), holder' = holder, asking' = asking, believes' = believes }
  // 期限には、譲りに出していても、取り下げて発券する。
  action issueAtDeadline = all {
    Set("before", "offered").contains(state), state' = "issued", hasTicket' = Set(holder), holder' = holder, asking' = asking, believes' = believes,
  }
  // 不正な転売と決めたのは、a が出した一件である。もう a のものでなければ、取り上げない。
  action withdraw = all { Set("before", "offered").contains(state), holder == "a", state' = "withdrawn", keepHolder }

  action step = {
    nondet p = PEOPLE.oneOf()
    nondet says = Set("before", "issued").oneOf()
    any { offer(says), takeBack, ask(p), giveUp(p), take(p), issue, issueAtDeadline, withdraw }
  }

  val oneHolder = PEOPLE.exists(p => RIGHTS.forall(r => rightHolder(r) == p) and believes == Set(p))
  val ticketIsHolders = hasTicket.subseteq(Set(holder)) and (state == "issued") == (hasTicket != Set())

  // 前件に届く例
  // 受け取った人が、もう一度譲る。
  run handedOnTwiceTest =
    init.then(offer("before")).then(ask("b")).then(take("b")).then(offer("before")).then(ask("c")).then(take("c")).then(issue)
      .expect(holder == "c" and hasTicket == Set("c"))
  // 二人が同時に求めても、受け取れるのは先に成立した一人である。
  run twoAskTest = init.then(offer("before")).then(ask("b")).then(ask("c")).then(take("b")).expect(oneHolder and holder == "b").then(take("c")).fail()
  // 求めたまま止まっても、持ち主は出した人のままで、また譲れる。
  run stoppedHalfwayTest = init.then(offer("before")).then(ask("b")).then(giveUp("b")).expect(holder == "a" and oneHolder).then(ask("c")).then(take("c")).expect(holder == "c")
  // 譲りに出したまま、発券の期限になる。その後の受け取りは成り立たない。
  run issuedWhileOfferedTest = init.then(offer("before")).then(ask("b")).then(issueAtDeadline).expect(hasTicket == Set("a")).then(take("b")).fail()
  // 端末が発券の前と示しても、発券した券は譲りに出せず、取り上げられもしない。
  run nothingAfterIssueTest = init.then(issue).then(any { offer("before"), withdraw }).fail()
  // 受け取った人の券は、前の持ち主の不正では取り上げない。
  run innocentReceiverTest = init.then(offer("before")).then(ask("b")).then(take("b")).then(withdraw).fail()
}
