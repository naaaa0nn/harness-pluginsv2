// 入れ子のエリアで、退場の記録が遅れても落ちても、残りのある人が入れ、一人の権利で二人が同時に入らないか（直した後）。
// 確かめる決まり：入場と退場の業務知識「退場を扱うか」「いま中にいるか」「人を入れる」「退場する」「退場を補う」、入場の精算の業務知識「残りを答えて入れる」「退場の記録を受ける」。
//
// 捨てたもの：入れ方、時刻、三段目のエリア、同じエリアの二つめの入口。本人は一人、エリアは外側（会場）と内側（前方エリア）の二つ、
// 発行した回数はエリアごとに1回か2回で、四通りの組み合わせをすべて試す。遅れている記録は、エリアごとに一つまでである。
// 退場の記録は、すぐ残ることも、遅れて届くことも、落ちることもある。
// つながる時（linked）は、二つのエリアが同じ記録を見る。つながらない時は、内側の入口は、外側の記録を知らない。
// 知人（friend）は、本人の券で入ろうとする。係が顔を照らし損ねても、中にいる間は記録が止めるかを見る。
//
//   neverTwoAtOnce     本人が中にいる間に、同じ権利で別の人を入れたことが無い
//   insideIsKnown      本人が中にいるエリアは、記録でも中にいる
//   neverTurnedAway    外にいて残りのある本人を、断ったことが無い
//   innerNeedsOuter    つながる時、内側にいて外側にいない、という記録にならない
//   entriesWithinIssued 入った回数は、エリアごとに、発行した回数を超えない
//   nobodyNeedsHelp    係が退場を補ったことが無い
//
//   quint verify "エリアと退場.qnt" --backend=tlc --invariants neverTwoAtOnce insideIsKnown neverTurnedAway innerNeedsOuter entriesWithinIssued → 違反なし
//   quint verify "エリアと退場.qnt" --backend=tlc --invariants nobodyNeedsHelp → 違反。退場の記録が落ちれば、係が補わなければ入れない
//   quint test "エリアと退場.qnt"                                            → 前件に届く例
module areas {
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
  def afterExit(rec: str -> bool, a: str): str -> bool =
    if (a == "outer" and linked) rec.set("outer", false).set("inner", false) else rec.set(a, false)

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
  def gateAdmits(a: str): bool = hasLeft(a) and not(recorded.get(a)) and (a == "inner" and linked implies recorded.get("outer"))

  // 本人が、入口の外に立つ。記録では中にいるなら、係が、顔と、外に立つことを確かめて、退場を補ってから入れる。
  action ownerEnters(a: str): bool = {
    val help = not(gateAdmits(a)) and hasLeft(a) and recorded.get(a)
    val fixed = if (help) afterExit(recorded, a) else recorded
    val ok = hasLeft(a) and not(fixed.get(a)) and (a == "inner" and linked implies fixed.get("outer"))
    all {
      atDoor(a), keepWorld,
      place' = if (ok) a else place, used' = if (ok) used.setBy(a, n => n + 1) else used, entries' = if (ok) entries.setBy(a, n => n + 1) else entries,
      recorded' = if (ok) fixed.set(a, true) else recorded,
      late' = if (ok and late.get(a) == "newest") late.set(a, "old") else late,
      turnedAway' = (turnedAway or (not(ok) and hasLeft(a))), helped' = (helped or help), twoAtOnce' = twoAtOnce,
    }
  }
  // 知人は、顔が違うので、係は退場を補わない。照らし損ねても、入口の答えに従う。
  action friendTries(a: str): bool = all {
    isIn(a), twoAtOnce' = (twoAtOnce or gateAdmits(a)), keepWorld,
    used' = used, entries' = entries, place' = place, recorded' = recorded, late' = late, turnedAway' = turnedAway, helped' = helped,
  }
  // 出ることは、誰も止めない。how は、記録がすぐ残る、遅れる、落ちる、のどれかである。
  action leave(a: str, how: str): bool = all {
    place == a, place' = if (a == "inner") "outer" else "out", keepWorld,
    how != "lost" implies handlesExit(a), how == "late" implies late.get(a) == "none",
    recorded' = if (how == "now") afterExit(recorded, a) else recorded,
    late' = if (how == "late") late.set(a, "newest") else late,
    used' = used, entries' = entries, twoAtOnce' = twoAtOnce, turnedAway' = turnedAway, helped' = helped,
  }
  // 遅れて届いた退場は、最後の入場より後のものだけが、出たことを表す。
  action exitArrives(a: str): bool = all {
    late.get(a) != "none", late' = late.set(a, "none"), keepWorld,
    recorded' = if (late.get(a) == "newest") afterExit(recorded, a) else recorded,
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
  val innerNeedsOuter = linked and recorded.get("inner") implies recorded.get("outer")
  val entriesWithinIssued = AREAS.forall(a => entries.get(a) <= issued.get(a))
  val nobodyNeedsHelp = not(helped)

  // 前件に届く例
  // つながる時は、内側の退場が落ちても、外側を出た記録があれば、係が補わずに、両方へもう一度入れる。
  run outerExitCoversInnerTest =
    initWith(true, 2, 2).then(ownerEnters("outer")).then(ownerEnters("inner")).then(leave("inner", "lost")).then(leave("outer", "now"))
      .expect(not(recorded.get("inner"))).then(ownerEnters("outer")).then(ownerEnters("inner")).expect(place == "inner" and not(helped))
  // つながらない時は、内側の入口が外側の退場を知らないので、係が補う。
  run clerkHelpsTest =
    initWith(false, 2, 2).then(ownerEnters("outer")).then(ownerEnters("inner")).then(leave("inner", "lost")).then(leave("outer", "now"))
      .expect(recorded.get("inner")).then(ownerEnters("outer")).then(ownerEnters("inner")).expect(place == "inner" and helped)
  // 遅れて届いた退場は、その後に入った人を、出たことにしない。
  run lateExitTest =
    initWith(true, 2, 1).then(ownerEnters("outer")).then(leave("outer", "late")).then(ownerEnters("outer")).then(exitArrives("outer"))
      .expect(recorded.get("outer"))
  // 一回だけ入れる会場では、出たら戻れない。
  run onceOnlyTest =
    initWith(false, 1, 2).then(ownerEnters("outer")).then(leave("outer", "lost")).then(ownerEnters("outer")).expect(place == "out" and not(turnedAway))
}
