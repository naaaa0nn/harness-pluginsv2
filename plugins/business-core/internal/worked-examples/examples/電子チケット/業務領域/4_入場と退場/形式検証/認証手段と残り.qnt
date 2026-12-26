// 名簿で入れる一つの入口で、認証手段や来場者の端末が何であっても、名簿の残りの回数だけ入れるか（直した後）。
// 確かめる決まりと、性質の名前（どれも入場と退場の業務知識）：
//   状態不変条件1「この入口が入れた回数は、名簿の残りの回数以下である」  neverMoreThanListed
//   前提「来場者が見せるもの」、導出「この入口での残り」                neverTurnedAwayWithUsesLeft、phoneNeverMatters
// 二つの列で入場が重なる場面（BDD-GATE-ADMISSION-006）は「二つの列の入場.qnt」で調べる。
//
// 捨てたもの：顔の確かめ、時刻、ほかの入口、退場。入ろうとする人は、いつも外にいるとした。退場は「エリアと退場.qnt」で調べる。
// 権利は、無いもの（none）、1回のもの（once）、2回のもの（twice）の三つである。
// 来場者の端末は、「入れます」とも「入れません」とも示せる。本当かどうかを問わず、両方を試す。
//
//   neverMoreThanListed         この入口が入れた回数は、名簿の残りの回数以下である
//   neverTurnedAwayWithUsesLeft 残りがある持ち主を断らない
//   phoneNeverMatters           端末が逆の値を示していたら答えが変わった、ということが一度も無い
//
//   quint verify "認証手段と残り.qnt" --backend=tlc --invariants neverMoreThanListed neverTurnedAwayWithUsesLeft phoneNeverMatters → 違反なし
//   quint test "認証手段と残り.qnt"                                                                                               → 前件に届く例
module one_gate {
  pure val RIGHTS: Set[str] = Set("none", "once", "twice")
  pure val METHODS: Set[str] = Set("screen", "paper")
  pure val LISTED: str -> int = Map("none" -> 0, "once" -> 1, "twice" -> 2)

  var entered: (str, str) -> int   // 権利と認証手段ごとに、入れた回数
  var wronglyTurnedAway: bool
  var swayed: bool                 // 端末の値で、答えが変わったことがある

  def uses(r: str): int = METHODS.fold(0, (sum, m) => sum + entered.get((r, m)))
  // 入れるかどうか。認証手段を問わず、この入口の入場をすべて数える。端末が示した says は、受け取っても使わない。
  def admits(r: str, says: bool): bool = uses(r) < LISTED.get(r)

  action init = all {
    entered' = tuples(RIGHTS, METHODS).mapBy(_ => 0), wronglyTurnedAway' = false, swayed' = false,
  }
  action show(r: str, m: str, says: bool): bool = {
    val ok = admits(r, says)
    all {
      entered' = if (ok) entered.setBy((r, m), n => n + 1) else entered,
      wronglyTurnedAway' = (wronglyTurnedAway or (not(ok) and uses(r) < LISTED.get(r))),
      swayed' = (swayed or ok != admits(r, not(says))),
    }
  }
  action stutter = all { entered' = entered, wronglyTurnedAway' = wronglyTurnedAway, swayed' = swayed }

  action step = {
    nondet r = RIGHTS.oneOf()
    nondet m = METHODS.oneOf()
    nondet says = Set(true, false).oneOf()
    any { show(r, m, says), stutter }
  }

  val neverMoreThanListed = RIGHTS.forall(r => uses(r) <= LISTED.get(r))
  val neverTurnedAwayWithUsesLeft = not(wronglyTurnedAway)
  val phoneNeverMatters = not(swayed)

  // 前件に届く例
  // 端末に「使いました」が残っていても、残りがあれば、二度目も入れる。
  run secondUseTest = init.then(show("twice", "paper", true)).then(show("twice", "screen", false)).expect(uses("twice") == 2)
  // 端末が「入れます」と示しても、権利が無ければ入れない。
  run fakeScreenTest = init.then(show("none", "screen", true)).expect(uses("none") == 0)
  // 画面の QR で入った後、紙の QR では入れない。
  run otherMethodTest = init.then(show("once", "screen", true)).then(show("once", "paper", true)).expect(uses("once") == 1)
}
