// 認証手段と残り.qnt の決まりを、一つずつ変える。plan が、変えた決まりの名前である。変えない plan は asAgreed で、今の決まりと同じに動く。
// 性質の意味は、認証手段と残り.qnt と同じである。どの plan でどの性質が落ちるかは、検証の記録.md にある。
module one_gate_before {
  // 券と、中の権利。both は、使える日の終わりが違う二つの権利を持つ。
  pure val TICKETS: str -> Set[str] = Map("none" -> Set("n"), "once" -> Set("o"), "twice" -> Set("t"), "both" -> Set("early", "late"))
  pure val RIGHTS: Set[str] = Set("n", "o", "t", "early", "late")
  pure val METHODS: Set[str] = Set("screen", "paper", "face", "staff")
  pure val LISTED: str -> int = Map("n" -> 0, "o" -> 1, "t" -> 2, "early" -> 1, "late" -> 1)
  pure val ENDS: str -> int = Map("n" -> 1, "o" -> 1, "t" -> 1, "early" -> 1, "late" -> 2)   // 使える日の終わり

  var entered: (str, str) -> int   // 権利と認証手段ごとに、入れた回数
  var wronglyTurnedAway: bool
  var swayed: bool                 // 端末の値で、答えが変わったことがある
  var wasted: bool                 // 先に終わる権利を残して、後に終わる権利を使ったことがある
  var plan: str                    // 変えた決まり

  def uses(r: str): int = METHODS.fold(0, (sum, m) => sum + entered.get((r, m)))
  // 数えた回数。認証手段を問わず、この入口の入場をすべて数える。
  def counted(r: str, m: str): int = if (plan == "perMethod") entered.get((r, m)) else if (plan == "staffNotCounted") uses(r) - entered.get((r, "staff")) else uses(r)
  // 使える権利。来場者の端末が示した says は、受け取っても使わない。
  def usable(t: str, m: str, says: bool): Set[str] =
    if (plan == "ignoreUses") TICKETS.get(t)
    else if (plan == "oncePerTicket") TICKETS.get(t).filter(r => TICKETS.get(t).forall(x => uses(x) == 0) and LISTED.get(r) > 0)
    else if (plan == "trustYes" and says) TICKETS.get(t)
    else if (plan == "trustNo" and not(says)) Set()
    else if (plan == "firstRightOnly") TICKETS.get(t).filter(r => r != "late" and counted(r, m) < LISTED.get(r))
    else TICKETS.get(t).filter(r => counted(r, m) < LISTED.get(r))
  // そのうち、使える日の終わりが最も早い権利を使う。
  def picks(t: str, m: str, says: bool, r: str): bool =
    usable(t, m, says).contains(r) and (plan == "anyOrder" or usable(t, m, says).forall(x => ENDS.get(r) <= ENDS.get(x)))
  def hasLeft(t: str): bool = TICKETS.get(t).exists(r => uses(r) < LISTED.get(r))

  action init = all {
    nondet p = Set("asAgreed", "ignoreUses", "perMethod", "staffNotCounted", "oncePerTicket", "trustYes", "trustNo", "firstRightOnly", "anyOrder").oneOf() plan' = p,
    entered' = tuples(RIGHTS, METHODS).mapBy(_ => 0), wronglyTurnedAway' = false, swayed' = false, wasted' = false,
  }
  action show(t: str, m: str, says: bool): bool = {
    nondet r = RIGHTS.oneOf()
    val ok = usable(t, m, says) != Set()
    all {
      if (ok) picks(t, m, says, r) else r == "n",
      entered' = if (ok) entered.setBy((r, m), n => n + 1) else entered,
      wronglyTurnedAway' = (wronglyTurnedAway or (not(ok) and hasLeft(t))),
      swayed' = (swayed or usable(t, m, says) != usable(t, m, not(says))),
      wasted' = (wasted or (ok and TICKETS.get(t).exists(x => uses(x) < LISTED.get(x) and ENDS.get(x) < ENDS.get(r)))),
      plan' = plan,
    }
  }
  action stutter = all { entered' = entered, wronglyTurnedAway' = wronglyTurnedAway, swayed' = swayed, wasted' = wasted, plan' = plan }
  action step = {
    nondet t = TICKETS.keys().oneOf()
    nondet m = METHODS.oneOf()
    nondet says = Set(true, false).oneOf()
    any { show(t, m, says), stutter }
  }

  val neverMoreThanListed = RIGHTS.forall(r => uses(r) <= LISTED.get(r))
  val neverTurnedAwayWithUsesLeft = not(wronglyTurnedAway)
  val phoneNeverMatters = not(swayed)
  val earliestFirst = not(wasted)

  // 変えた決まり。どの検査も、--step で一つを選ぶ。
  action stepAsAgreed = all { plan == "asAgreed", step }                 // 決まりを変えない。どの性質も通る
  action stepIgnoreUses = all { plan == "ignoreUses", step }             // 残りを確かめない
  action stepPerMethod = all { plan == "perMethod", step }               // 認証手段ごとに数える
  action stepStaffNotCounted = all { plan == "staffNotCounted", step }   // 運営が探して入れた入場を数えない
  action stepOncePerTicket = all { plan == "oncePerTicket", step }       // 一度使った券は、すべて断る
  action stepTrustYes = all { plan == "trustYes", step }                 // 画面の「まだ使っていません」を信じて入れる
  action stepTrustNo = all { plan == "trustNo", step }                   // 画面の「使いました」を信じて断る
  action stepFirstRightOnly = all { plan == "firstRightOnly", step }     // 券の中の、ほかの権利を探さない
  action stepAnyOrder = all { plan == "anyOrder", step }                 // 使う権利の順を決めない
}
