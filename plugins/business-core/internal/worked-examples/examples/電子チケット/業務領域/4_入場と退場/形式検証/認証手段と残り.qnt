// 一つの入口で、認証手段や来場者の端末の表示が何であっても、名簿の残りの回数だけ入れるか。
// 決まり：入場と退場の業務知識の「この入口での残り」「使う権利」「来場者が見せるもの」。
//   neverMoreThanListed          権利ごとに、入れた回数が、名簿の残りを超えない
//   neverTurnedAwayWithUsesLeft  残りのある持ち主を断らない
//   phoneNeverMatters            来場者の端末が逆の表示をしていても、答えが同じである
//   earliestFirst                先に終わる権利が残っている時に、後に終わる権利を使わない
module one_gate {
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

  def uses(r: str): int = METHODS.fold(0, (sum, m) => sum + entered.get((r, m)))
  // 数えた回数。認証手段を問わず、この入口の入場をすべて数える。
  def counted(r: str, m: str): int = uses(r)
  // 使える権利。来場者の端末が示した says は、受け取っても使わない。
  def usable(t: str, m: str, says: bool): Set[str] = TICKETS.get(t).filter(r => counted(r, m) < LISTED.get(r))
  // そのうち、使える日の終わりが最も早い権利を使う。
  def picks(t: str, m: str, says: bool, r: str): bool =
    usable(t, m, says).contains(r) and usable(t, m, says).forall(x => ENDS.get(r) <= ENDS.get(x))
  def hasLeft(t: str): bool = TICKETS.get(t).exists(r => uses(r) < LISTED.get(r))

  action init = all {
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
    }
  }
  action stutter = all { entered' = entered, wronglyTurnedAway' = wronglyTurnedAway, swayed' = swayed, wasted' = wasted }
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

  // 場面に届いた例
  // 端末に「使いました」が残っていても、残りがあれば、二度目も入れる。
  run secondUseTest = init.then(show("twice", "paper", true)).then(show("twice", "screen", false)).expect(uses("t") == 2)
  // 端末が「入れます」と示しても、権利が無ければ入れない。
  run fakeScreenTest = init.then(show("none", "screen", true)).expect(uses("n") == 0)
  // 画面の QR で入った後、紙の QR でも、窓口係が探しても、入れない。
  run otherMethodTest = init.then(show("once", "screen", true)).then(show("once", "paper", true)).then(show("once", "staff", true)).expect(uses("o") == 1)
  // 二つの権利を持つ券は、先に終わる権利から使い、二度入れる。
  run twoRightsTest = init.then(show("both", "face", true)).expect(uses("early") == 1 and uses("late") == 0).then(show("both", "face", true)).expect(uses("late") == 1)
}
