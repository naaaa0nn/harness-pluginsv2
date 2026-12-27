// 譲渡、リセール、発券が重なっても、途中で止まっても、券の持ち主が一人に決まり、発券した人がそのまま使えるか（直した後）。
// 確かめる決まりと、性質の名前（どれも譲渡と発券の業務知識）：
//   状態不変条件1「一つの券の持ち主は、いつも一人である」      oneHolder、neverTaken、givenAsChosen
//   状態不変条件2「発券した券の持ち主は、変わらない」          ticketIsHolders
//   遷移制約（申し出とリセールの間は発券の前を通る。発券した後は動かず、取り上げた後は発券の前へ戻すだけ）  neverSkips
// 読んだ後にほかの操作が先に確定する場面（BDD-TICKET-ISSUING-006、012）は「券の操作の重なり.qnt」で調べる。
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
//   neverSkips       譲渡の申し出とリセールの間を直に移らず、発券した後は動かず、取り上げた後は、発券の前へ戻るだけである
//
//   quint verify "券の持ち主.qnt" --backend=tlc --invariants oneHolder ticketIsHolders neverTaken givenAsChosen neverSkips → 違反なし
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
  var was: str              // 一つ前の券の状態

  def rightHolder(r: str): str = holder

  action init = all {
    state' = "before", chosen' = "", offeredBy' = "", taken' = false, wrongPerson' = false,
    holder' = "a", asking' = Set(), believes' = Set("a"), hasTicket' = Set(), was' = "before",
  }
  action keepHolder = all { holder' = holder, asking' = asking, believes' = believes, hasTicket' = hasTicket, keepPast }
  action keepPast = all { taken' = taken, wrongPerson' = wrongPerson, was' = state }
  action notOffered(s: str): bool = all { state' = s, chosen' = "", offeredBy' = "" }
  action keepOffer = all { state' = state, chosen' = chosen, offeredBy' = offeredBy }
  def isOffered: bool = Set("giving", "selling").contains(state)

  // 端末が示した says は、受け取っても使わない。発券の前かは、主催者の側の記録 state だけで決める。
  // 出せるのは、発券の前だけである。だから、譲渡とリセールの両方には出せない。
  action give(p: str, says: str): bool = all { state == "before", p != holder, state' = "giving", chosen' = p, offeredBy' = holder, keepHolder }
  action sell(says: str): bool = all { state == "before", state' = "selling", chosen' = "", offeredBy' = holder, keepHolder }
  action takeBack = all { isOffered, notOffered("before"), keepHolder }
  // 相手が断る。持ち主は変わらない。
  action decline(p: str): bool = all { state == "giving", p == chosen, notOffered("before"), keepHolder }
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
    holder' = p, asking' = asking.exclude(Set(p)), believes' = believes.exclude(Set(holder)).union(Set(p)), hasTicket' = hasTicket, was' = state,
  }
  action issue = all { state == "before", notOffered("issued"), keepPast, hasTicket' = Set(holder), holder' = holder, asking' = asking, believes' = believes }
  // 期限には、譲渡やリセールに出していても、取り下げて発券する。
  action issueAtDeadline = all {
    state == "before" or isOffered, notOffered("issued"), keepPast, hasTicket' = Set(holder), holder' = holder, asking' = asking, believes' = believes,
  }
  // 不正な転売と決めたのは、a が出した一件である。もう a のものでなければ、取り上げない。
  action withdraw = all { state == "before" or isOffered, holder == "a", notOffered("withdrawn"), keepHolder }

  // 異議で、取り上げが誤りと分かり、券を戻す。期限の21時を過ぎたかは「券の操作の重なり.qnt」で調べる。
  action restore = all { state == "withdrawn", notOffered("before"), keepHolder }

  action step = {
    nondet p = PEOPLE.oneOf()
    nondet says = Set("before", "issued").oneOf()
    any { give(p, says), sell(says), takeBack, decline(p), ask(p), giveUp(p), take(p), issue, issueAtDeadline, withdraw, restore }
  }

  val oneHolder = PEOPLE.exists(p => RIGHTS.forall(r => rightHolder(r) == p) and believes == Set(p))
  val ticketIsHolders = hasTicket.subseteq(Set(holder)) and (state == "issued") == (hasTicket != Set())
  val neverTaken = not(taken)
  val givenAsChosen = not(wrongPerson)
  val neverSkips = and {
    not(was == "giving" and state == "selling"), not(was == "selling" and state == "giving"),
    was == "issued" implies state == "issued", was == "withdrawn" implies Set("withdrawn", "before").contains(state),
  }

  // 前件に届く例
  // リセールで買った人が、譲渡する。
  run handedOnTwiceTest =
    init.then(sell("before")).then(ask("b")).then(take("b")).then(give("c", "before")).then(ask("c")).then(take("c")).then(issue)
      .expect(holder == "c" and hasTicket == Set("c"))
  // リセールで二人が同時に求めても、買えるのは先に成立した一人である。
  run twoAskTest = init.then(sell("before")).then(ask("b")).then(ask("c")).then(take("b")).expect(oneHolder and holder == "b").then(take("c")).fail()
  // 譲渡は、決めた相手でなければ受け取れない。
  run onlyChosenTest = init.then(give("b", "before")).then(ask("c")).fail()
  // BDD-TICKET-ISSUING-017：断られた券は、元の持ち主のもので、リセールに出せる。断った人は、もう受け取れない。
  run declinedTest = init.then(give("b", "before")).then(ask("b")).then(decline("b")).expect(holder == "a" and oneHolder).then(sell("before")).expect(state == "selling")
  // 譲渡を申し出ている券は、リセールに出せない。
  run notBothTest = init.then(give("b", "before")).then(sell("before")).fail()
  // リセールを取り下げて譲渡に替えた後は、前に買おうとした人は受け取れない。
  run changedWayTest = init.then(sell("before")).then(ask("c")).then(takeBack).then(give("b", "before")).then(take("c")).fail()
  // BDD-TICKET-ISSUING-025：戻した券は、取り上げた時の持ち主のもので、また譲れる。
  run restoredTest =
    init.then(sell("before")).then(withdraw).then(restore).expect(state == "before" and holder == "a" and oneHolder)
      .then(give("b", "before")).then(ask("b")).then(take("b")).expect(holder == "b")
  // 取り上げている間は、出せず、発券もできない。
  run nothingAfterWithdrawTest = init.then(sell("before")).then(withdraw).expect(state == "withdrawn").then(any { give("b", "before"), sell("before"), issue, issueAtDeadline }).fail()
  // 求めたまま止まっても、持ち主は出した人のままで、また出せる。
  run stoppedHalfwayTest = init.then(sell("before")).then(ask("b")).then(giveUp("b")).expect(holder == "a" and oneHolder).then(ask("c")).then(take("c")).expect(holder == "c")
  // リセールに出したまま、発券の期限になる。その後は買えない。
  run issuedWhileOfferedTest = init.then(sell("before")).then(ask("b")).then(issueAtDeadline).expect(hasTicket == Set("a")).then(take("b")).fail()
  // 端末が発券の前と示しても、発券した券は出せず、取り上げられもしない。
  run nothingAfterIssueTest = init.then(issue).then(any { give("b", "before"), sell("before"), withdraw }).fail()
  // 買った人の券は、前の持ち主の不正では取り上げない。
  run innocentReceiverTest = init.then(sell("before")).then(ask("b")).then(take("b")).then(withdraw).fail()
}
