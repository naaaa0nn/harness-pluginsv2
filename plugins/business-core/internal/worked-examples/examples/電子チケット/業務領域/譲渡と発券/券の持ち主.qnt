// 譲渡、リセール、発券が重なっても、途中で止まっても、券の持ち主が一人に決まり、発券した人がそのまま使えるか（直した後）。
// 確かめる決まり：譲渡と発券の業務知識「譲渡を申し出る」「譲渡を受け取る」「リセールに出す」「リセールで買う」「取り下げる」「発券する」「不正な転売と決める」「持ち主の端末が求めること」。
//
// 捨てたもの：値段、回数、ほかの券。券は一枚で、中の権利は二つ、人は三人である。
// 譲渡は、相手を一人決める。リセールは、誰でも買える。
// 受け取りも、買うことも、求めてから成立するまでに間がある。その間に、ほかの人が受け取ることも、取り下げも、発券も起き、そのまま止まることもある。
// 持ち主の端末は、発券の前とも、発券したとも示せる。本当かどうかを問わず、両方を試す。
// 中の権利は、持ち主を持たない。誰のものかは、券の持ち主で決まる。
// believes は、自分が持ち主だと伝えられている人の集まりである。hasTicket は、入れる券を手元に持つ人の集まりである。
//
//   oneHolder        券の持ち主は、いつも一人で、中のどの権利もその人のものであり、自分のものだと伝えられている人とも同じである
//   ticketIsHolders  入れる券を持つ人は、いまの持ち主だけである
//   neverTaken       自分では出していない人から、券が移ったことが無い
//   givenAsChosen    譲渡で受け取ったのは、持ち主が決めた相手だけである
//
//   quint verify "券の持ち主.qnt" --backend=tlc --invariants oneHolder ticketIsHolders neverTaken givenAsChosen → 違反なし
//   quint test "券の持ち主.qnt"                                                      → 前件に届く例
module ticket_holder {
  pure val PEOPLE: Set[str] = Set("a", "b", "c")
  pure val RIGHTS: Set[str] = Set("grounds", "front")
  var state: str            // "before"、"giving"（譲渡を申し出ている）、"selling"（リセールに出している）、"issued"、"withdrawn"
  var chosen: str           // 譲渡の相手。無ければ ""
  var offeredBy: str        // いま出している人。無ければ ""
  var taken: bool
  var wrongPerson: bool
  var holder: str
  var asking: Set[str]      // 受け取りを求めて、まだ成立していない人
  var believes: Set[str]
  var hasTicket: Set[str]

  def rightHolder(r: str): str = holder

  action init = all {
    state' = "before", chosen' = "", offeredBy' = "", taken' = false, wrongPerson' = false,
    holder' = "a", asking' = Set(), believes' = Set("a"), hasTicket' = Set(),
  }
  action keepHolder = all { holder' = holder, asking' = asking, believes' = believes, hasTicket' = hasTicket, keepPast }
  action keepPast = all { taken' = taken, wrongPerson' = wrongPerson }
  action notOffered(s: str): bool = all { state' = s, chosen' = "", offeredBy' = "" }
  action keepOffer = all { state' = state, chosen' = chosen, offeredBy' = offeredBy }
  def isOffered: bool = Set("giving", "selling").contains(state)

  // 端末が示した says は、受け取っても使わない。発券の前かは、主催者の側の記録 state だけで決める。
  // 出せるのは、発券の前だけである。だから、譲渡とリセールの両方には出せない。
  action give(p: str, says: str): bool = all { state == "before", p != holder, state' = "giving", chosen' = p, offeredBy' = holder, keepHolder }
  action sell(says: str): bool = all { state == "before", state' = "selling", chosen' = "", offeredBy' = holder, keepHolder }
  action takeBack = all { isOffered, notOffered("before"), keepHolder }
  def mayTake(p: str): bool = p != holder and (state == "selling" or (state == "giving" and p == chosen))
  action ask(p: str): bool = all {
    mayTake(p), asking' = asking.union(Set(p)), keepOffer, keepPast, holder' = holder, believes' = believes, hasTicket' = hasTicket,
  }
  // 途中で止まる。持ち主には、何も起きない。
  action giveUp(p: str): bool = all {
    asking.contains(p), asking' = asking.exclude(Set(p)), keepOffer, keepPast, holder' = holder, believes' = believes, hasTicket' = hasTicket,
  }
  // 成立するその時に、まだその人が受け取れるかを確かめ、券の持ち主を一度に替える。
  action take(p: str): bool = all {
    asking.contains(p), mayTake(p), notOffered("before"),
    taken' = (taken or offeredBy != holder), wrongPerson' = (wrongPerson or (state == "giving" and p != chosen)),
    holder' = p, asking' = asking.exclude(Set(p)), believes' = believes.exclude(Set(holder)).union(Set(p)), hasTicket' = hasTicket,
  }
  action issue = all { state == "before", notOffered("issued"), keepPast, hasTicket' = Set(holder), holder' = holder, asking' = asking, believes' = believes }
  // 期限には、譲渡やリセールに出していても、取り下げて発券する。
  action issueAtDeadline = all {
    state == "before" or isOffered, notOffered("issued"), keepPast, hasTicket' = Set(holder), holder' = holder, asking' = asking, believes' = believes,
  }
  // 不正な転売と決めたのは、a が出した一件である。もう a のものでなければ、取り上げない。
  action withdraw = all { state == "before" or isOffered, holder == "a", notOffered("withdrawn"), keepHolder }

  action step = {
    nondet p = PEOPLE.oneOf()
    nondet says = Set("before", "issued").oneOf()
    any { give(p, says), sell(says), takeBack, ask(p), giveUp(p), take(p), issue, issueAtDeadline, withdraw }
  }

  val oneHolder = PEOPLE.exists(p => RIGHTS.forall(r => rightHolder(r) == p) and believes == Set(p))
  val ticketIsHolders = hasTicket.subseteq(Set(holder)) and (state == "issued") == (hasTicket != Set())
  val neverTaken = not(taken)
  val givenAsChosen = not(wrongPerson)

  // 前件に届く例
  // リセールで買った人が、譲渡する。
  run handedOnTwiceTest =
    init.then(sell("before")).then(ask("b")).then(take("b")).then(give("c", "before")).then(ask("c")).then(take("c")).then(issue)
      .expect(holder == "c" and hasTicket == Set("c"))
  // リセールで二人が同時に求めても、買えるのは先に成立した一人である。
  run twoAskTest = init.then(sell("before")).then(ask("b")).then(ask("c")).then(take("b")).expect(oneHolder and holder == "b").then(take("c")).fail()
  // 譲渡は、決めた相手でなければ受け取れない。
  run onlyChosenTest = init.then(give("b", "before")).then(ask("c")).fail()
  // 譲渡を申し出ている券は、リセールに出せない。
  run notBothTest = init.then(give("b", "before")).then(sell("before")).fail()
  // リセールを取り下げて譲渡に替えた後は、前に買おうとした人は受け取れない。
  run changedWayTest = init.then(sell("before")).then(ask("c")).then(takeBack).then(give("b", "before")).then(take("c")).fail()
  // 求めたまま止まっても、持ち主は出した人のままで、また出せる。
  run stoppedHalfwayTest = init.then(sell("before")).then(ask("b")).then(giveUp("b")).expect(holder == "a" and oneHolder).then(ask("c")).then(take("c")).expect(holder == "c")
  // リセールに出したまま、発券の期限になる。その後は買えない。
  run issuedWhileOfferedTest = init.then(sell("before")).then(ask("b")).then(issueAtDeadline).expect(hasTicket == Set("a")).then(take("b")).fail()
  // 端末が発券の前と示しても、発券した券は出せず、取り上げられもしない。
  run nothingAfterIssueTest = init.then(issue).then(any { give("b", "before"), sell("before"), withdraw }).fail()
  // 買った人の券は、前の持ち主の不正では取り上げない。
  run innocentReceiverTest = init.then(sell("before")).then(ask("b")).then(take("b")).then(withdraw).fail()
}
