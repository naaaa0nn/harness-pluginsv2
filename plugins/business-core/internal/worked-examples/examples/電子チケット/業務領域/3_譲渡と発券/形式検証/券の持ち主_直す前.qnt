// 券の持ち主.qnt の決まりを、一つずつ変える。plan が、変えた決まりの名前である。変えない plan は asAgreed で、今の決まりと同じに動く。
// 性質の意味は、券の持ち主.qnt と同じである。どの plan でどの性質が落ちるかは、検証の記録.md にある。
module ticket_holder_before {
  pure val PEOPLE: Set[str] = Set("a", "b", "c")
  pure val RIGHTS: Set[str] = Set("grounds", "front")
  var plan: str
  var state: str               // 券の持ち主.qnt と同じ。"released" は、releaseFirst だけが使う。だれのものでもない
  var chosen: str
  var offeredBy: str
  var apart: str               // bothWays だけが使う。譲渡とは別に残した、リセールの出品者。無ければ ""
  var taken: bool
  var wrongPerson: bool
  var rightHolder: str -> str  // 権利ごとの持ち主。"" は、だれのものでもない
  var asking: Set[str]
  var believes: Set[str]
  var hasTicket: Set[str]
  var was: str

  def holder: str = rightHolder.get("grounds")
  def isOffered: bool = Set("giving", "selling").contains(state)

  action init = {
    nondet p = PLANS.oneOf()
    initWith(p)
  }
  action initWith(p: str): bool = all {
    plan' = p, state' = "before", chosen' = "", offeredBy' = "", apart' = "", taken' = false, wrongPerson' = false,
    rightHolder' = RIGHTS.mapBy(_ => "a"), asking' = Set(), believes' = Set("a"), hasTicket' = Set(), was' = "before",
  }
  action keepPast = all { plan' = plan, taken' = taken, wrongPerson' = wrongPerson, was' = state }
  action keepHolder = all { rightHolder' = rightHolder, asking' = asking, believes' = believes, hasTicket' = hasTicket, keepPast }
  action offerAs(s: str, p: str, by: str): bool = all { state' = s, chosen' = p, offeredBy' = by, apart' = apart }
  action keepOffer = offerAs(state, chosen, offeredBy)

  // 出してよいか。says は、持ち主の端末が示した状態である。
  def mayOffer(says: str): bool = or {
    state == "before",
    plan == "takeAfterIssue" and state == "issued",
    plan == "trustPhone" and state == "issued" and says == "before",
    plan == "offerAfterWithdraw" and state == "withdrawn",
    plan == "switchDirectly" and isOffered,
  }
  action give(p: str, says: str): bool = all { mayOffer(says), plan == "giveToSelf" or p != holder, offerAs("giving", p, holder), keepHolder }
  action sell(says: str): bool = all { mayOffer(says), offerAs("selling", "", holder), keepHolder }
  action takeBack = all { isOffered, offerAs("before", "", ""), keepHolder }
  action decline(p: str): bool = all { state == "giving", p == chosen, offerAs("before", "", ""), keepHolder }
  def mayTake(p: str): bool = (plan == "giveToSelf" or p != holder) and (state == "selling" or (state == "giving" and (plan == "takeAnyone" or p == chosen)))
  action ask(p: str): bool = all {
    mayTake(p), asking' = asking.union(Set(p)), keepOffer, keepPast, rightHolder' = rightHolder, believes' = believes, hasTicket' = hasTicket,
  }
  action giveUp(p: str): bool = all {
    asking.contains(p), asking' = asking.exclude(Set(p)), keepOffer, keepPast, rightHolder' = rightHolder, believes' = believes, hasTicket' = hasTicket,
  }
  action moveTo(p: str): bool = all {
    rightHolder' = RIGHTS.mapBy(_ => p), asking' = asking.exclude(Set(p)), hasTicket' = hasTicket,
    believes' = (if (plan == "notTold") believes else believes.exclude(Set(holder))).union(Set(p)),
  }
  action take(p: str): bool = all {
    plan != "eachRight", plan != "releaseFirst", asking.contains(p), mayTake(p) or plan == "takeUnchecked" and state != "issued" and state != "withdrawn", offerAs("before", "", ""), moveTo(p),
    plan' = plan, taken' = (taken or offeredBy != holder), wrongPerson' = (wrongPerson or (state == "giving" and p != chosen)), was' = state,
  }
  action issue = all {
    state == "before" or plan == "issueWhileOffered" and isOffered, offerAs("issued", "", ""), keepPast,
    hasTicket' = Set(holder), rightHolder' = rightHolder, asking' = asking, believes' = believes,
  }
  action issueAtDeadline = all {
    state == "before" or isOffered, offerAs("issued", "", ""), keepPast, hasTicket' = Set(holder), rightHolder' = rightHolder, asking' = asking, believes' = believes,
  }
  action withdraw = all { state == "before" or isOffered or plan == "withdrawAfterIssue" and state == "issued", holder == "a", offerAs("withdrawn", "", ""), keepHolder }
  action restore = all { state == "withdrawn", offerAs("before", "", ""), keepHolder }

  // showTicket：発券した券を写して渡すだけで、受け取った人も持ち主とする。
  action showTicket(p: str): bool = all {
    plan == "showTicket", state == "issued", believes' = believes.union(Set(p)), hasTicket' = hasTicket.union(Set(p)), keepOffer, keepPast, rightHolder' = rightHolder, asking' = asking,
  }
  // eachRight：権利を一つずつ、受け取る人のものにする。
  action takeRight(r: str, p: str): bool = all {
    plan == "eachRight", asking.contains(p), isOffered, p != rightHolder.get(r), rightHolder' = rightHolder.set(r, p),
    believes' = RIGHTS.map(x => if (x == r) p else rightHolder.get(x)), keepOffer, keepPast, asking' = asking, hasTicket' = hasTicket,
  }
  // releaseFirst：先に譲る人から外し、後から受け取る人のものにする。
  action release = all {
    plan == "releaseFirst", isOffered, asking != Set(), offerAs("released", chosen, offeredBy), keepPast, rightHolder' = RIGHTS.mapBy(_ => ""), believes' = Set(), asking' = asking, hasTicket' = hasTicket,
  }
  action attach(p: str): bool = all { plan == "releaseFirst", state == "released", asking.contains(p), offerAs("before", "", ""), moveTo(p), keepPast }
  // bothWays：譲渡を申し出たまま、別の記録としてリセールにも出す。片方が成立しても、もう片方は残る。
  action sellApart = all { plan == "bothWays", state == "giving", apart == "", apart' = holder, state' = state, chosen' = chosen, offeredBy' = offeredBy, keepHolder }
  action buyApart(p: str): bool = all {
    plan == "bothWays", apart != "", p != holder, apart' = "", state' = state, chosen' = chosen, offeredBy' = offeredBy, moveTo(p),
    plan' = plan, taken' = (taken or apart != holder), wrongPerson' = wrongPerson, was' = state,
  }

  action step = {
    nondet p = PEOPLE.oneOf()
    nondet r = RIGHTS.oneOf()
    nondet says = Set("before", "issued").oneOf()
    any {
      give(p, says), sell(says), takeBack, decline(p), ask(p), giveUp(p), take(p), issue, issueAtDeadline, withdraw, restore,
      showTicket(p), takeRight(r, p), release, attach(p), sellApart, buyApart(p),
    }
  }

  val oneHolder = PEOPLE.exists(p => RIGHTS.forall(r => rightHolder.get(r) == p) and believes == Set(p))
  val ticketIsHolders = hasTicket.subseteq(Set(holder)) and (state == "issued") == (hasTicket != Set())
  val neverTaken = not(taken)
  val givenAsChosen = not(wrongPerson)
  val neverSkips = and {
    not(was == "giving" and state == "selling"), not(was == "selling" and state == "giving"),
    was == "issued" implies state == "issued", was == "withdrawn" implies Set("withdrawn", "before").contains(state),
  }

  // 変えた決まり。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "showTicket", "eachRight", "releaseFirst", "bothWays", "takeUnchecked", "takeAnyone", "notTold", "giveToSelf", "takeAfterIssue", "trustPhone", "withdrawAfterIssue", "issueWhileOffered", "switchDirectly", "offerAfterWithdraw")
  action stepAsAgreed = all { plan == "asAgreed", step }                       // 決まりを変えない。どの性質も通る
  action stepShowTicket = all { plan == "showTicket", step }                   // 券を写して渡すだけで、譲ったことになる
  action stepEachRight = all { plan == "eachRight", step }                     // 権利ごとに、一つずつ持ち主を替える
  action stepReleaseFirst = all { plan == "releaseFirst", step }               // 先に譲る人から外し、後から受け取る人のものにする
  action stepBothWays = all { plan == "bothWays", step }                       // 譲渡の申し出とリセールを、別々に残す
  action stepTakeUnchecked = all { plan == "takeUnchecked", step }             // 成立する時に、まだ受け取れるかを確かめない
  action stepTakeAnyone = all { plan == "takeAnyone", step }                   // 譲渡を、決めた相手でない人も受け取れる
  action stepNotTold = all { plan == "notTold", step }                         // 券が移ったことを、前の持ち主に知らせない
  action stepGiveToSelf = all { plan == "giveToSelf", step }                   // 自分に申し出て、自分で受け取れる
  action stepTakeAfterIssue = all { plan == "takeAfterIssue", step }           // 発券した後も、譲れる
  action stepTrustPhone = all { plan == "trustPhone", step }                   // 発券したかを、持ち主の端末が示す状態で決める
  action stepWithdrawAfterIssue = all { plan == "withdrawAfterIssue", step }   // 発券した券も、取り上げる
  action stepIssueWhileOffered = all { plan == "issueWhileOffered", step }     // 申し出や出品が続いていても、持ち主が発券できる
  action stepSwitchDirectly = all { plan == "switchDirectly", step }           // 取り下げずに、譲渡とリセールを切り替える
  action stepOfferAfterWithdraw = all { plan == "offerAfterWithdraw", step }   // 取り上げた券も、譲れる
}
