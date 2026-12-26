// 入れ子のエリアで、退場の記録が遅れても落ちても、残りのある人が入れ、一人の権利で二人が同時に入らないか（直す前）。
// 数と捨てたものは「エリアと退場.qnt」と同じである。退場の扱いだけが違う五つの案を並べる。
//
//   quint run "エリアと退場_直す前.qnt" --step=stepEachAlone --invariant=innerNeedsOuter
//     → 違反。エリアごとに別々に数えると、前方エリアの中にいたまま、会場の外にいる記録になる。
//   quint run "エリアと退場_直す前.qnt" --step=stepNoHelp --invariant=neverTurnedAway
//     → 違反。記録だけで断ると、退場の記録が落ちた人は、残りがあっても、もう入れない。
//   quint run "エリアと退場_直す前.qnt" --step=stepNoHelp --invariant=neverTwoAtOnce
//     → 違反なし。二人が入らないことだけを見ていると、断りすぎに気づけない。
//   quint run "エリアと退場_直す前.qnt" --step=stepIgnoreExit --invariant=neverTwoAtOnce
//     → 違反。退場を見ずに残りだけで入れると、2回の権利で、二人が同時に入る。
//   quint run "エリアと退場_直す前.qnt" --step=stepArrivalOrder --invariant=insideIsKnown
//     → 違反。届いた時に出たとすると、遅れて届いた前の退場で、中にいる人が外にいることになる。
//   quint run "エリアと退場_直す前.qnt" --step=stepGiveBack --invariant=entriesWithinIssued
//     → 違反。退場を補う時に内側の1回を戻すと、発行した回数より多く入れる。
module areas_before {
  pure val AREAS: Set[str] = Set("outer", "inner")

  var linked: bool
  var issued: str -> int
  var used: str -> int
  var entries: str -> int      // 本当に入った回数
  var place: str               // 本人が本当にいる所。"out"、"outer"、"inner"
  var recorded: str -> bool    // 記録では、そのエリアの中にいる
  var late: str -> str         // 遅れている退場の記録。"none"、"newest"（最後の入場より後の退場）、"old"（前の退場）
  var twoAtOnce: bool
  var turnedAway: bool
  var helped: bool             // 係が退場を補った

  def isIn(a: str): bool = place == "inner" or (place == "outer" and a == "outer")
  def atDoor(a: str): bool = if (a == "outer") place == "out" else place == "outer"
  def hasLeft(a: str): bool = used.get(a) < issued.get(a)
  // 一回だけ入れるエリアでは、退場を扱わない。
  def handlesExit(a: str): bool = issued.get(a) >= 2
  // 外側を出れば、内側も出た。つながらない時、内側の入口は、外側の退場を知らない。
  def afterExit(rec: str -> bool, a: str, together: bool): str -> bool =
    if (together and a == "outer" and linked) rec.set("outer", false).set("inner", false) else rec.set(a, false)

  action init = {
    nondet l = Set(true, false).oneOf()
    nondet o = Set(1, 2).oneOf()
    nondet i = Set(1, 2).oneOf()
    initWith(l, o, i)
  }
  action initWith(l: bool, o: int, i: int): bool = all {
    linked' = l, issued' = Map("outer" -> o, "inner" -> i), used' = AREAS.mapBy(_ => 0), entries' = AREAS.mapBy(_ => 0), place' = "out",
    recorded' = AREAS.mapBy(_ => false), late' = AREAS.mapBy(_ => "none"), twoAtOnce' = false, turnedAway' = false, helped' = false,
  }
  action keepWorld = all { linked' = linked, issued' = issued }

  // 入口が答える。残りがあり、記録では中におらず、つながる時は外側にいること。
  def gateAdmits(a: str, seesExit: bool): bool = hasLeft(a) and not(seesExit and recorded.get(a)) and (a == "inner" and linked implies recorded.get("outer"))

  // 本人が、入口の外に立つ。記録では中にいるなら、係が、顔と、外に立つことを確かめて、退場を補ってから入れる。
  action ownerEnters(a: str, together: bool, helps: bool, seesExit: bool, givesBack: bool): bool = {
    val help = helps and not(gateAdmits(a, seesExit)) and hasLeft(a) and recorded.get(a)
    val fixed = if (help) afterExit(recorded, a, together) else recorded
    val ok = hasLeft(a) and not(seesExit and fixed.get(a)) and (a == "inner" and linked implies fixed.get("outer"))
    all {
      atDoor(a), keepWorld,
      place' = if (ok) a else place, used' = if (ok and not(help and givesBack)) used.setBy(a, n => n + 1) else used, entries' = if (ok) entries.setBy(a, n => n + 1) else entries,
      recorded' = if (ok) fixed.set(a, true) else recorded,
      late' = if (ok and late.get(a) == "newest") late.set(a, "old") else late,
      turnedAway' = (turnedAway or (not(ok) and hasLeft(a))), helped' = (helped or help), twoAtOnce' = twoAtOnce,
    }
  }
  // 知人は、顔が違うので、係は退場を補わない。照らし損ねても、入口の答えに従う。
  action friendTries(a: str, seesExit: bool): bool = all {
    isIn(a), twoAtOnce' = (twoAtOnce or gateAdmits(a, seesExit)), keepWorld,
    used' = used, entries' = entries, place' = place, recorded' = recorded, late' = late, turnedAway' = turnedAway, helped' = helped,
  }
  // 出ることは、誰も止めない。how は、記録がすぐ残る、遅れる、落ちる、のどれかである。
  action leave(a: str, how: str, together: bool): bool = all {
    place == a, place' = if (a == "inner") "outer" else "out", keepWorld,
    how != "lost" implies handlesExit(a), how == "late" implies late.get(a) == "none",
    recorded' = if (how == "now") afterExit(recorded, a, together) else recorded,
    late' = if (how == "late") late.set(a, "newest") else late,
    used' = used, entries' = entries, twoAtOnce' = twoAtOnce, turnedAway' = turnedAway, helped' = helped,
  }
  // byTime なら、最後の入場より後の退場だけを、出たこととする。
  action exitArrives(a: str, together: bool, byTime: bool): bool = all {
    late.get(a) != "none", late' = late.set(a, "none"), keepWorld,
    recorded' = if (not(byTime) or late.get(a) == "newest") afterExit(recorded, a, together) else recorded,
    used' = used, entries' = entries, place' = place, twoAtOnce' = twoAtOnce, turnedAway' = turnedAway, helped' = helped,
  }
  action actions(together: bool, helps: bool, seesExit: bool, byTime: bool, givesBack: bool): bool = any {
    { nondet a = AREAS.oneOf() ownerEnters(a, together, helps, seesExit, givesBack) },
    { nondet a = AREAS.oneOf() friendTries(a, seesExit) },
    { nondet a = AREAS.oneOf()
      nondet how = Set("now", "late", "lost").oneOf()
      leave(a, how, together) },
    { nondet a = AREAS.oneOf() exitArrives(a, together, byTime) },
  }
  action step = stepEachAlone
  // 案1：外側を出ても、内側の記録に触れない。
  action stepEachAlone = actions(false, true, true, true, false)
  // 案2：記録で中にいる人は、係が見ても入れない。
  action stepNoHelp = actions(true, false, true, true, false)
  // 案3：退場を見ずに、残りだけで決める。
  action stepIgnoreExit = actions(true, true, false, true, false)
  // 案4：退場の記録が届いたら、いつの退場でも、出たとする。
  action stepArrivalOrder = actions(true, true, true, false, false)
  // 案5：退場の記録が無かった1回を、使わなかったことにして戻す。
  action stepGiveBack = actions(true, true, true, true, true)

  val neverTwoAtOnce = not(twoAtOnce)
  val insideIsKnown = AREAS.forall(a => isIn(a) implies recorded.get(a))
  val neverTurnedAway = not(turnedAway)
  val innerNeedsOuter = linked and recorded.get("inner") implies recorded.get("outer")
  val entriesWithinIssued = AREAS.forall(a => entries.get(a) <= issued.get(a))
}
