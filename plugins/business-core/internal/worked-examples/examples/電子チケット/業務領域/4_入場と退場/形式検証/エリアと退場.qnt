// 退場の記録が遅れても落ちても、残りのある本人が入れ、本人が中にいる間は次の一人が入らず、エリアの内外の記録が食い違わないか。
// 決まり：入場と退場の業務知識の「いま中にいるか」「すぐ外側に入っているか」「退場を補う」「出来事の順序」。
// friend は、本人の券で入ろうとする知人。係と端末は、知人のためには退場を補わない。
//   neverTwoAtOnce           本人が中にいる間に、同じ権利で知人を入れない
//   insideIsKnown            本人が中にいるエリアは、記録でも中にいる
//   neverTurnedAway          外にいて残りのある本人を断らない
//   innerNeedsOuter          オンライン入場のエリアどうしで、内側にいて外側にいない記録にならない
//   entriesWithinIssued      入った回数が、発行した回数を超えない
//   innerThroughOuter        内側に入った人は、外側の権利も使っている
//   nobodyNeedsHelp          係が退場を補う場面が無い（違反する。補う決まりが要る）
//   innerNeedsOuterOffline   オフライン入場のエリアを含んでも、記録が食い違わない（違反する。食い違いは残る）
module areas {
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
  def afterExit(rec: str -> bool, a: str): str -> bool = AREAS.mapBy(x =>
    if (x == a or (online.get(x) and online.get(a) and above(x).contains(a))) false else rec.get(x))
  def afterHelp(rec: str -> bool, a: str): str -> bool = afterExit(rec, a)
  // すぐ外側に入っているか。答える側が外側の入場を知らなければ、入口が外側の中にあるので、立っていることで足りる。
  def outerIsFine(rec: str -> bool, a: str): bool =
    outer(a) != "out" and online.get(a) and online.get(outer(a)) implies rec.get(outer(a))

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
  def gateAdmits(rec: str -> bool, a: str): bool = hasLeft(a) and not(rec.get(a)) and outerIsFine(rec, a)

  // 本人が、入口の外に立つ。記録では中にいるなら、係が、顔と、外に立つことを確かめて、退場を補ってから入れる。
  action ownerEnters(a: str): bool = {
    val help = not(gateAdmits(recorded, a)) and hasLeft(a) and recorded.get(a)
    val fixed = if (help) afterHelp(recorded, a) else recorded
    val ok = gateAdmits(fixed, a)
    all {
      atDoor(a), keepWorld,
      place' = if (ok) a else place, entries' = if (ok) entries.setBy(a, n => n + 1) else entries,
      used' = if (ok) used.setBy(a, n => n + 1) else used,
      recorded' = if (ok) fixed.set(a, true) else recorded,
      late' = if (ok and late.get(a) == "newest") late.set(a, "old") else late,
      turnedAway' = (turnedAway or (not(ok) and hasLeft(a))), helped' = (helped or help), twoAtOnce' = twoAtOnce,
    }
  }
  // 知人は、顔が違うので、係は退場を補わない。照らし損ねても、入口の答えに従う。
  action friendTries(a: str): bool = all {
    isIn(a), twoAtOnce' = (twoAtOnce or gateAdmits(recorded, a)), keepWorld,
    used' = used, entries' = entries, place' = place, recorded' = recorded, late' = late, turnedAway' = turnedAway, helped' = helped,
  }
  // 出ることは、誰も止めない。how は、記録がすぐ残る、遅れる、落ちる、のどれかである。
  action leave(a: str, how: str): bool = all {
    place == a, place' = outer(a), keepWorld,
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
  val innerNeedsOuter = AREAS.forall(a => above(a).forall(o => online.get(a) and online.get(o) and recorded.get(a) implies recorded.get(o)))
  val entriesWithinIssued = AREAS.forall(a => entries.get(a) <= issued.get(a))
  // 内側のエリアに入った人は、外側のエリアの権利も使っている。
  val innerThroughOuter = AREAS.forall(a => above(a).forall(o => entries.get(a) > 0 implies entries.get(o) > 0))
  val nobodyNeedsHelp = not(helped)
  val innerNeedsOuterOffline = AREAS.forall(a => above(a).forall(o => recorded.get(a) implies recorded.get(o)))

  // 場面に届いた例
  pure val ALL_LINKED: str -> bool = Map("a" -> true, "b" -> true, "c" -> true)
  pure val NONE_LINKED: str -> bool = Map("a" -> false, "b" -> false, "c" -> false)
  pure val TWICE: str -> int = Map("a" -> 2, "b" -> 2, "c" -> 2)
  // 並ぶだけのエリアでは、どこからでも入れる。先に入っておくエリアは無い。
  run flatTest =
    initWith("flat", ALL_LINKED, TWICE).then(ownerEnters("c")).then(leave("c", "now")).then(ownerEnters("b")).expect(place == "b" and not(turnedAway))
  // 二段でも、いちばん外側を出た記録が一つあれば、係が補わずに、三つともにもう一度入れる。
  run outermostExitCoversAllTest =
    initWith("chain", ALL_LINKED, TWICE).then(ownerEnters("a")).then(ownerEnters("b")).then(ownerEnters("c"))
      .then(leave("c", "lost")).then(leave("b", "lost")).then(leave("a", "now")).expect(AREAS.forall(x => not(recorded.get(x))))
      .then(ownerEnters("a")).then(ownerEnters("b")).then(ownerEnters("c")).expect(place == "c" and not(helped))
  // オフライン入場では、内側の入口が外側の退場を知らないので、係が補う。
  run clerkHelpsTest =
    initWith("one", NONE_LINKED, TWICE).then(ownerEnters("a")).then(ownerEnters("b")).then(leave("b", "lost")).then(leave("a", "now"))
      .expect(recorded.get("b")).then(ownerEnters("a")).then(ownerEnters("b")).expect(place == "b" and helped)
  // 外側だけがオフライン入場でも、内側の入口に立つ人は入れる。
  run outerUnknownTest =
    initWith("one", ALL_LINKED.set("a", false), TWICE).then(ownerEnters("a")).then(ownerEnters("b")).expect(place == "b" and not(turnedAway))
  // 遅れて届いた退場は、その後に入った人を、出たことにしない。
  run lateExitTest =
    initWith("one", ALL_LINKED, TWICE).then(ownerEnters("a")).then(leave("a", "late")).then(ownerEnters("a")).then(exitArrives("a"))
      .expect(recorded.get("a"))
  // 本人が中にいる間は、残りがあっても、知人は入れない。
  run friendStoppedTest =
    initWith("one", ALL_LINKED, TWICE).then(ownerEnters("a")).then(friendTries("a")).expect(hasLeft("a") and isIn("a") and not(twoAtOnce))
  // 一回だけ入れるエリアでは、出たら戻れない。
  run onceOnlyTest =
    initWith("one", NONE_LINKED, TWICE.set("a", 1)).then(ownerEnters("a")).then(leave("a", "lost")).then(ownerEnters("a")).expect(place == "out" and not(turnedAway))
  // 内側のエリアを出ても、外側の中にはいる。外側の残りの1回で、知人は入れない。
  run innerExitOnlyTest =
    initWith("one", ALL_LINKED, TWICE).then(ownerEnters("a")).then(ownerEnters("b")).then(leave("b", "now")).then(friendTries("a")).expect(recorded.get("a") and hasLeft("a") and not(twoAtOnce))
}
