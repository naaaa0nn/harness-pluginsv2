// 名簿で入れる一つの入口で、入れ方や来場者の端末が何であっても、名簿の残りの回数だけ入れるか（直した後）。
// 確かめる決まり：入場と退場の業務知識「来場者が見せるもの」「この入口での残り」「人を入れる」「退場する」「札で戻る」。
//
// 捨てたもの：顔の確かめ、時刻、ほかの入口。権利は、無いもの（none）、1回のもの（once）、2回のもの（twice）の三つである。
// 来場者の端末は、「入れます」とも「入れません」とも示せる。本当かどうかを問わず、両方を試す。
// 戻り札は、once の持ち主だけが受け取ることにした。札の決まりは、回数に関わらないからである。
//
//   neverMoreThanListed         この入口が入れた回数は、名簿の残りの回数以下である
//   neverTurnedAwayWithUsesLeft 残りがある持ち主を断らない
//   phoneNeverMatters           端末が逆の値を示していたら答えが変わった、ということが一度も無い
//
//   quint verify "入れ方と残り.qnt" --backend=tlc --invariants neverMoreThanListed neverTurnedAwayWithUsesLeft phoneNeverMatters → 違反なし
//   quint test "入れ方と残り.qnt"                                                                                               → 前件に届く例
module one_gate {
  pure val RIGHTS: Set[str] = Set("none", "once", "twice")
  pure val METHODS: Set[str] = Set("screen", "paper")
  pure val LISTED: str -> int = Map("none" -> 0, "once" -> 1, "twice" -> 2)

  var entered: (str, str) -> int   // 権利と入れ方ごとに、入れた回数
  var inside: bool                 // once の持ち主が中にいる
  var pass: bool                   // once の持ち主が、戻り札を持つ
  var wronglyTurnedAway: bool
  var swayed: bool                 // 端末の値で、答えが変わったことがある

  def uses(r: str): int = METHODS.fold(0, (sum, m) => sum + entered.get((r, m)))
  // 入れるかどうか。入れ方を問わず、この入口の入場をすべて数える。端末が示した says は、受け取っても使わない。
  def admits(r: str, says: bool): bool = uses(r) < LISTED.get(r)

  action init = all {
    entered' = tuples(RIGHTS, METHODS).mapBy(_ => 0), inside' = false, pass' = false, wronglyTurnedAway' = false, swayed' = false,
  }
  action show(r: str, m: str, says: bool): bool = {
    val ok = admits(r, says)
    all {
      r == "once" implies not(inside),
      entered' = if (ok) entered.setBy((r, m), n => n + 1) else entered,
      inside' = (inside or (ok and r == "once")), pass' = pass,
      wronglyTurnedAway' = (wronglyTurnedAway or (not(ok) and uses(r) < LISTED.get(r))),
      swayed' = (swayed or ok != admits(r, not(says))),
    }
  }
  action leave(withPass: bool): bool = all {
    inside, inside' = false, pass' = withPass, entered' = entered, wronglyTurnedAway' = wronglyTurnedAway, swayed' = swayed,
  }
  action comeBack = all {
    pass, not(inside), inside' = true, pass' = false, entered' = entered, wronglyTurnedAway' = wronglyTurnedAway, swayed' = swayed,
  }
  action stutter = all { entered' = entered, inside' = inside, pass' = pass, wronglyTurnedAway' = wronglyTurnedAway, swayed' = swayed }

  action step = {
    nondet r = RIGHTS.oneOf()
    nondet m = METHODS.oneOf()
    nondet says = Set(true, false).oneOf()
    nondet withPass = Set(true, false).oneOf()
    any { show(r, m, says), leave(withPass), comeBack, stutter }
  }

  val neverMoreThanListed = RIGHTS.forall(r => uses(r) <= LISTED.get(r))
  val neverTurnedAwayWithUsesLeft = not(wronglyTurnedAway)
  val phoneNeverMatters = not(swayed)

  // 前件に届く例
  // 端末に「使いました」が残っていても、残りがあれば、二度目も入れる。
  run secondUseTest = init.then(show("twice", "paper", true)).then(show("twice", "screen", false)).expect(uses("twice") == 2)
  // 端末が「入れます」と示しても、権利が無ければ入れない。
  run fakeScreenTest = init.then(show("none", "screen", true)).expect(uses("none") == 0 and not(inside))
  // 画面の QR で入った後、紙の QR では入れない。
  run otherMethodTest =
    init.then(show("once", "screen", true)).then(leave(false)).then(show("once", "paper", true)).expect(uses("once") == 1 and not(inside))
  // 戻り札なら、権利を使わずに戻れる。札は一度しか使えない。
  run comeBackTest =
    init.then(show("once", "paper", true)).then(leave(true)).then(comeBack).expect(inside and uses("once") == 1 and not(pass))
}
