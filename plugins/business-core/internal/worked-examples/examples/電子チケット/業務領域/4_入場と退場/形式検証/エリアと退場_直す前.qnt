// エリアの並び方が違っても、退場の記録が遅れても落ちても、残りのある人が入れ、一人の権利で二人が同時に入らないか（直す前）。
// 並び方、数、捨てたものは「エリアと退場.qnt」と同じである。退場と外側の扱いだけが違う九つの案を並べる。
// 案1、2 は状態不変条件2、案5、6、9 は状態不変条件3、案7、8 は状態不変条件1、案3、4 は残りのある人を断らないことを取り違えた形である。
//
//   quint run "エリアと退場_直す前.qnt" --step=stepEachAlone --invariant=innerNeedsOuter
//     → 違反。エリアごとに別々に数えると、内側にいたまま、外側の外にいる記録になる。
//   quint run "エリアと退場_直す前.qnt" --step=stepNextOnly --invariant=innerNeedsOuter
//     → 違反。すぐ内側だけを出たとすると、二段の時に、いちばん内側にいたまま、いちばん外側の外にいる記録になる。
//   quint run "エリアと退場_直す前.qnt" --step=stepAsksUnknown --invariant=neverTurnedAway
//     → 違反。知らない外側の入場を求めると、外側だけがオフライン入場の時に、そこに立つ本人を断る。
//   quint run "エリアと退場_直す前.qnt" --step=stepNoHelp --invariant=neverTurnedAway
//     → 違反。記録だけで断ると、退場の記録が落ちた人は、残りがあっても、もう入れない。
//   quint run "エリアと退場_直す前.qnt" --step=stepNoHelp --invariant=neverTwoAtOnce
//     → 違反なし。二人が入らないことだけを見ていると、断りすぎに気づけない。
//   quint run "エリアと退場_直す前.qnt" --step=stepIgnoreExit --invariant=neverTwoAtOnce
//     → 違反。退場を見ずに残りだけで入れると、2回の権利で、二人が同時に入る。
//   quint run "エリアと退場_直す前.qnt" --step=stepArrivalOrder --invariant=insideIsKnown
//     → 違反。届いた時に出たとすると、遅れて届いた前の退場で、中にいる人が外にいることになる。
//   quint run "エリアと退場_直す前.qnt" --step=stepGiveBack --invariant=entriesWithinIssued
//     → 違反。退場を補う時に1回を戻すと、発行した回数より多く入れる。
//   quint run "エリアと退場_直す前.qnt" --step=stepIgnoreUses --invariant=entriesWithinIssued
//     → 違反。残りを確かめずに入れると、発行した回数より多く入れる。
//   quint run "エリアと退場_直す前.qnt" --step=stepHelpAnyone --invariant=neverTwoAtOnce
//     → 違反。顔を確かめずに退場を補うと、本人が中にいる間に、知人が入れる。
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

  def outer(a: str): str = OUTER.get(shape).get(a)
  // すべての外側。三つのエリアでは、二つまでである。
  def above(a: str): Set[str] = {
    val p = outer(a)
    if (p == "out") Set() else Set(p, outer(p)).exclude(Set("out"))
  }
  def isIn(a: str): bool = place == a or (place != "out" and above(place).contains(a))
  def atDoor(a: str): bool = place == outer(a)
  def hasLeft(a: str): bool = used.get(a) < issued.get(a)
  // 一回だけ入れるエリアでは、退場を扱わない。
  def handlesExit(a: str): bool = issued.get(a) >= 2
  // 外側を出れば、内側も、何段でもすべて出た。知るのは、同じ記録を見る、オンライン入場のエリアどうしだけである。
  def afterExit(rec: str -> bool, a: str, plan: str): str -> bool = AREAS.mapBy(x =>
    if (x == a) false
    else if (plan != "each" and online.get(x) and online.get(a) and (if (plan == "nextOnly") outer(x) == a else above(x).contains(a))) false
    else rec.get(x))
  // すぐ外側に入っているか。答える側が外側の入場を知らなければ、入口が外側の中にあるので、立っていることで足りる。
  def outerIsFine(rec: str -> bool, a: str, plan: str): bool =
    outer(a) != "out" and online.get(a) and (online.get(outer(a)) or plan == "asksUnknown") implies online.get(outer(a)) and rec.get(outer(a))

  action init = {
    nondet s = OUTER.keys().oneOf()
    nondet l = AREAS.setOfMaps(Set(true, false)).oneOf()
    nondet i = AREAS.setOfMaps(Set(1, 2)).oneOf()
    initWith(s, l, i)
  }
  action initWith(s: str, l: str -> bool, i: str -> int): bool = all {
    shape' = s, online' = l, issued' = i, used' = AREAS.mapBy(_ => 0), entries' = AREAS.mapBy(_ => 0), place' = "out",
    recorded' = AREAS.mapBy(_ => false), late' = AREAS.mapBy(_ => "none"), twoAtOnce' = false, turnedAway' = false, helped' = false,
  }
  action keepWorld = all { shape' = shape, online' = online, issued' = issued }

  // 入口が答える。残りがあり、記録では中におらず、すぐ外側にいること。
  def gateAdmits(rec: str -> bool, a: str, plan: str): bool = (hasLeft(a) or plan == "ignoreUses") and not(plan != "ignoreExit" and rec.get(a)) and outerIsFine(rec, a, plan)

  // 本人が、入口の外に立つ。記録では中にいるなら、係が、顔と、外に立つことを確かめて、退場を補ってから入れる。
  action ownerEnters(a: str, plan: str): bool = {
    val help = plan != "noHelp" and not(gateAdmits(recorded, a, plan)) and hasLeft(a) and recorded.get(a)
    val fixed = if (help) afterExit(recorded, a, plan) else recorded
    val ok = gateAdmits(fixed, a, plan)
    all {
      atDoor(a), keepWorld,
      place' = if (ok) a else place, entries' = if (ok) entries.setBy(a, n => n + 1) else entries,
      used' = if (ok and not(help and plan == "giveBack")) used.setBy(a, n => n + 1) else used,
      recorded' = if (ok) fixed.set(a, true) else recorded,
      late' = if (ok and late.get(a) == "newest") late.set(a, "old") else late,
      turnedAway' = (turnedAway or (not(ok) and hasLeft(a))), helped' = (helped or help), twoAtOnce' = twoAtOnce,
    }
  }
  // 知人は、顔が違うので、係は退場を補わない。照らし損ねても、入口の答えに従う。
  action friendTries(a: str, plan: str): bool = all {
    isIn(a), twoAtOnce' = (twoAtOnce or gateAdmits(if (plan == "helpAnyone") afterExit(recorded, a, plan) else recorded, a, plan)), keepWorld,
    used' = used, entries' = entries, place' = place, recorded' = recorded, late' = late, turnedAway' = turnedAway, helped' = helped,
  }
  // 出ることは、誰も止めない。how は、記録がすぐ残る、遅れる、落ちる、のどれかである。
  action leave(a: str, how: str, plan: str): bool = all {
    place == a, place' = outer(a), keepWorld,
    how != "lost" implies handlesExit(a), how == "late" implies late.get(a) == "none",
    recorded' = if (how == "now") afterExit(recorded, a, plan) else recorded,
    late' = if (how == "late") late.set(a, "newest") else late,
    used' = used, entries' = entries, twoAtOnce' = twoAtOnce, turnedAway' = turnedAway, helped' = helped,
  }
  // 遅れて届いた退場は、最後の入場より後のものだけが、出たことを表す。
  action exitArrives(a: str, plan: str): bool = all {
    late.get(a) != "none", late' = late.set(a, "none"), keepWorld,
    recorded' = if (plan == "arrivalOrder" or late.get(a) == "newest") afterExit(recorded, a, plan) else recorded,
    used' = used, entries' = entries, place' = place, twoAtOnce' = twoAtOnce, turnedAway' = turnedAway, helped' = helped,
  }
  action actions(plan: str): bool = any {
    { nondet a = AREAS.oneOf() ownerEnters(a, plan) },
    { nondet a = AREAS.oneOf() friendTries(a, plan) },
    { nondet a = AREAS.oneOf()
      nondet how = Set("now", "late", "lost").oneOf()
      leave(a, how, plan) },
    { nondet a = AREAS.oneOf() exitArrives(a, plan) },
  }
  action step = stepEachAlone
  // 案1：外側を出ても、内側の記録に触れない。
  action stepEachAlone = actions("each")
  // 案2：外側を出たら、すぐ内側だけを出たとする。
  action stepNextOnly = actions("nextOnly")
  // 案3：外側の入場が、いつも記録にあるものとする。
  action stepAsksUnknown = actions("asksUnknown")
  // 案4：記録で中にいる人は、係が見ても入れない。
  action stepNoHelp = actions("noHelp")
  // 案5：退場を見ずに、残りだけで決める。
  action stepIgnoreExit = actions("ignoreExit")
  // 案6：退場の記録が届いたら、いつの退場でも、出たとする。
  action stepArrivalOrder = actions("arrivalOrder")
  // 案7：退場の記録が無かった1回を、使わなかったことにして戻す。
  action stepGiveBack = actions("giveBack")
  // 案8：残りを確かめない。
  action stepIgnoreUses = actions("ignoreUses")
  // 案9：係が、顔を確かめずに退場を補う。
  action stepHelpAnyone = actions("helpAnyone")

  val neverTwoAtOnce = not(twoAtOnce)
  val insideIsKnown = AREAS.forall(a => isIn(a) implies recorded.get(a))
  val neverTurnedAway = not(turnedAway)
  val innerNeedsOuter = AREAS.forall(a => above(a).forall(o => online.get(a) and online.get(o) and recorded.get(a) implies recorded.get(o)))
  val entriesWithinIssued = AREAS.forall(a => entries.get(a) <= issued.get(a))
}
