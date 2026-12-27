// エリアと退場.qnt の決まりを、一つずつ変える。plan が、変えた決まりの名前である。変えない plan は asAgreed で、今の決まりと同じに動く。
// 性質の意味は、エリアと退場.qnt と同じである。どの plan でどの性質が落ちるかは、検証の記録.md にある。
module areas_before {
  pure val AREAS: Set[str] = Set("a", "b", "c")
  // 形ごとの、すぐ外側のエリア。"out" は、どのエリアの中にも無いこと。
  pure val OUTER: str -> (str -> str) = Map(
    "flat"   -> Map("a" -> "out", "b" -> "out", "c" -> "out"),  // 並ぶだけ
    "one"    -> Map("a" -> "out", "b" -> "a", "c" -> "out"),    // 一段と、離れた一つ
    "chain"  -> Map("a" -> "out", "b" -> "a", "c" -> "b"),      // 二段
    "branch" -> Map("a" -> "out", "b" -> "a", "c" -> "a")       // 枝分かれ
  )

  var shape: str
  var online: str -> bool      // オンライン入場のエリアか
  var issued: str -> int
  var used: str -> int
  var entries: str -> int      // 本当に入った回数
  var place: str               // 本人が本当にいる、いちばん内側のエリア。"out" は、どこにもいない
  var recorded: str -> bool    // 記録では、そのエリアの中にいる
  var late: str -> str         // 遅れている退場の記録。"none"、"newest"（最後の入場より後の退場）、"old"（前の退場）
  var twoAtOnce: bool
  var turnedAway: bool
  var helped: bool             // 係が退場を補った
  var plan: str                // 変えた決まり

  def outer(a: str): str = OUTER.get(shape).get(a)
  // すべての外側。三つのエリアでは、二つまでである。
  def above(a: str): Set[str] = {
    val p = outer(a)
    if (p == "out") Set() else Set(p, outer(p)).exclude(Set("out"))
  }
  def isIn(a: str): bool = place == a or (place != "out" and above(place).contains(a))
  def atDoor(a: str): bool = place == outer(a) or (plan == "noDoor" or plan == "noOuterCheckNoDoor") and place == "out"
  def hasLeft(a: str): bool = used.get(a) < issued.get(a)
  // 一回だけ入れるエリアでは、退場を扱わない。
  def handlesExit(a: str): bool = issued.get(a) >= 2
  // 外側を出れば、内側も、何段でもすべて出た。知るのは、同じ記録を見る、オンライン入場のエリアどうしだけである。
  def afterExit(rec: str -> bool, a: str): str -> bool = AREAS.mapBy(x =>
    if (x == a or (if (plan == "eachAlone") false else if (plan == "nextOnly") online.get(x) and online.get(a) and outer(x) == a else if (plan == "exitReachesOut") online.get(x) and online.get(a) and (above(x).contains(a) or above(a).contains(x)) else (online.get(x) and online.get(a) and above(x).contains(a)))) false else rec.get(x))
  def afterHelp(rec: str -> bool, a: str): str -> bool = (if (plan == "helpThisAreaOnly") rec.set(a, false) else afterExit(rec, a))
  // すぐ外側に入っているか。答える側が外側の入場を知らなければ、入口が外側の中にあるので、立っていることで足りる。
  def outerIsFine(rec: str -> bool, a: str): bool =
    if (plan == "asksUnknown") outer(a) != "out" and online.get(a) implies online.get(outer(a)) and rec.get(outer(a))
    else if (plan == "noOuterCheck" or plan == "noOuterCheckNoDoor") true
    else outer(a) != "out" and online.get(a) and online.get(outer(a)) implies rec.get(outer(a))

  action init = {
    nondet s = OUTER.keys().oneOf()
    nondet l = AREAS.setOfMaps(Set(true, false)).oneOf()
    nondet i = AREAS.setOfMaps(Set(1, 2)).oneOf()
    nondet p = PLANS.oneOf()
    initWith(s, l, i, p)
  }
  action initWith(s: str, l: str -> bool, i: str -> int, p: str): bool = all {
    plan' = p,
    shape' = s, online' = l, issued' = i, used' = AREAS.mapBy(_ => 0), entries' = AREAS.mapBy(_ => 0), place' = "out",
    recorded' = AREAS.mapBy(_ => false), late' = AREAS.mapBy(_ => "none"), twoAtOnce' = false, turnedAway' = false, helped' = false,
  }
  action keepWorld = all { shape' = shape, online' = online, issued' = issued, plan' = plan }

  // 入口が答える。残りがあり、記録では中におらず、すぐ外側にいること。
  def gateAdmits(rec: str -> bool, a: str): bool = (plan == "ignoreUses" or hasLeft(a)) and (plan == "ignoreInside" or not(rec.get(a))) and outerIsFine(rec, a)

  // 本人が、入口の外に立つ。記録では中にいるなら、係が、顔と、外に立つことを確かめて、退場を補ってから入れる。
  action ownerEnters(a: str): bool = {
    val help = plan != "noHelp" and not(gateAdmits(recorded, a)) and (plan == "helpWithoutUses" or hasLeft(a)) and recorded.get(a)
    val fixed = if (help) afterHelp(recorded, a) else recorded
    val ok = gateAdmits(fixed, a)
    all {
      atDoor(a), keepWorld,
      place' = if (ok) a else place, entries' = if (ok) entries.setBy(a, n => n + 1) else entries,
      used' = if (ok and not(help and plan == "giveBack")) used.setBy(a, n => n + 1) else used,
      recorded' = if (ok) (if (plan == "entryNotSeen" and used.get(a) > 0) fixed else fixed.set(a, true)) else recorded,
      late' = if (ok and late.get(a) == "newest") late.set(a, "old") else late,
      turnedAway' = (turnedAway or (not(ok) and hasLeft(a))), helped' = (helped or help), twoAtOnce' = twoAtOnce,
    }
  }
  // 知人は、顔が違うので、係は退場を補わない。照らし損ねても、入口の答えに従う。
  action friendTries(a: str): bool = all {
    isIn(a), twoAtOnce' = (twoAtOnce or gateAdmits((if (plan == "helpAnyone") afterHelp(recorded, a) else recorded), a)), keepWorld,
    used' = used, entries' = entries, place' = place, recorded' = recorded, late' = late, turnedAway' = turnedAway, helped' = helped,
  }
  // 出ることは、誰も止めない。how は、記録がすぐ残る、遅れる、落ちる、のどれかである。
  action leave(a: str, how: str): bool = all {
    place == a, place' = outer(a), keepWorld,
    how != "lost" implies plan != "neverRecordExit" and (plan == "exitForOnce" or handlesExit(a)), how == "late" implies late.get(a) == "none",
    recorded' = if (how == "now") afterExit(recorded, a) else recorded,
    late' = if (how == "late") late.set(a, "newest") else late,
    used' = used, entries' = entries, twoAtOnce' = twoAtOnce, turnedAway' = turnedAway, helped' = helped,
  }
  // 遅れて届いた退場は、最後の入場より後のものだけが、出たことを表す。
  action exitArrives(a: str): bool = all {
    late.get(a) != "none", late' = late.set(a, "none"), keepWorld,
    recorded' = if (plan == "arrivalOrder" or late.get(a) == "newest") (if (plan == "lateThisAreaOnly") recorded.set(a, false) else afterExit(recorded, a)) else recorded,
    used' = used, entries' = entries, place' = place, twoAtOnce' = twoAtOnce, turnedAway' = turnedAway, helped' = helped,
  }
  action step = any {
    { nondet a = AREAS.oneOf() ownerEnters(a) },
    { nondet a = AREAS.oneOf() friendTries(a) },
    { nondet a = AREAS.oneOf()
      nondet how = Set("now", "late", "lost").oneOf()
      leave(a, how) },
    { nondet a = AREAS.oneOf() exitArrives(a) },
  }

  val neverTwoAtOnce = not(twoAtOnce)
  val insideIsKnown = AREAS.forall(a => isIn(a) implies recorded.get(a))
  val neverTurnedAway = not(turnedAway)
  val innerNeedsOuter = AREAS.forall(a => above(a).forall(o => online.get(a) and online.get(o) and recorded.get(a) implies recorded.get(o)))
  val entriesWithinIssued = AREAS.forall(a => entries.get(a) <= issued.get(a))
  // 内側のエリアに入った人は、外側のエリアの権利も使っている。
  val innerThroughOuter = AREAS.forall(a => above(a).forall(o => entries.get(a) > 0 implies entries.get(o) > 0))
  val nobodyNeedsHelp = not(helped)
  val innerNeedsOuterOffline = AREAS.forall(a => above(a).forall(o => recorded.get(a) implies recorded.get(o)))

  // 変えた決まり。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "eachAlone", "nextOnly", "exitReachesOut", "lateThisAreaOnly", "helpThisAreaOnly", "noOuterCheck", "noDoor", "noOuterCheckNoDoor", "asksUnknown", "ignoreInside", "entryNotSeen", "helpAnyone", "arrivalOrder", "noHelp", "helpWithoutUses", "ignoreUses", "giveBack", "exitForOnce", "neverRecordExit")
  action stepAsAgreed = all { plan == "asAgreed", step }                       // 決まりを変えない。どの性質も通る
  action stepEachAlone = all { plan == "eachAlone", step }                     // 外側を出ても、内側の記録に触れない
  action stepNextOnly = all { plan == "nextOnly", step }                       // 外側を出たら、すぐ内側だけを出たとする
  action stepExitReachesOut = all { plan == "exitReachesOut", step }           // 内側を出たら、外側も出たとする
  action stepLateThisAreaOnly = all { plan == "lateThisAreaOnly", step }       // 遅れて届いた退場では、そのエリアだけを出たとする
  action stepHelpThisAreaOnly = all { plan == "helpThisAreaOnly", step }       // 補った退場では、そのエリアだけを出たとする
  action stepNoOuterCheck = all { plan == "noOuterCheck", step }               // 入る時に、すぐ外側にいるかを確かめない
  action stepNoDoor = all { plan == "noDoor", step }                           // 外側に入っていない人が、内側の入口に立てる
  action stepNoOuterCheckNoDoor = all { plan == "noOuterCheckNoDoor", step }   // 上の二つを一緒に外す
  action stepAsksUnknown = all { plan == "asksUnknown", step }                 // 知らない外側の入場も、求める
  action stepIgnoreInside = all { plan == "ignoreInside", step }               // 中にいるかを見ない
  action stepEntryNotSeen = all { plan == "entryNotSeen", step }               // 入り直しても、中にいるとしない
  action stepHelpAnyone = all { plan == "helpAnyone", step }                   // 顔を照らさずに、退場を補う
  action stepArrivalOrder = all { plan == "arrivalOrder", step }               // 退場の記録が届いた時に、出たとする
  action stepNoHelp = all { plan == "noHelp", step }                           // 退場を補わない
  action stepHelpWithoutUses = all { plan == "helpWithoutUses", step }         // 残りが無くても、退場を補う
  action stepIgnoreUses = all { plan == "ignoreUses", step }                   // 残りを確かめない
  action stepGiveBack = all { plan == "giveBack", step }                       // 退場を補う時に、使った1回を戻す
  action stepExitForOnce = all { plan == "exitForOnce", step }                 // 1回の権利でも、退場を記録する
  action stepNeverRecordExit = all { plan == "neverRecordExit", step }         // 2回以上の権利でも、退場を記録しない
}
