// 一つの入口で、入れ方が違っても、名簿の残りの回数だけ入れるか（直した後）。
// 確かめる決まり：入口の入場の業務知識「この入口での残り」「人を入れる」「会場を出る」「札で戻る」。
//
// 捨てたもの：顔の確かめ、時刻、ほかの入口。権利は、1回のもの（day）と2回のもの（bath）の二つである。
// 戻り札は会場だけのものなので、day の持ち主だけが受け取る。
//
//   neverMoreThanListed この入口が入れた回数は、名簿の残りの回数以下である
//   neverTurnedAwayWithUsesLeft 残りがある持ち主を断らない
//
//   quint verify "入れ方と残り.qnt" --backend=tlc --invariants neverMoreThanListed neverTurnedAwayWithUsesLeft → 違反なし
//   quint test "入れ方と残り.qnt"                                                                             → 前件に届く例
module one_gate {
  pure val RIGHTS: Set[str] = Set("day", "bath")
  pure val METHODS: Set[str] = Set("stamp", "screen", "paper")
  pure val LISTED: str -> int = Map("day" -> 1, "bath" -> 2)

  var entered: (str, str) -> int   // 権利と入れ方ごとに、入れた回数
  var inside: bool                 // day の持ち主が中にいる
  var pass: bool                   // day の持ち主が、戻り札を持つ
  var wronglyTurnedAway: bool

  def uses(r: str): int = METHODS.fold(0, (sum, m) => sum + entered.get((r, m)))

  action init = all {
    entered' = tuples(RIGHTS, METHODS).mapBy(_ => 0), inside' = false, pass' = false, wronglyTurnedAway' = false,
  }
  // 入れ方を問わず、この入口の入場をすべて数える。
  action show(r: str, m: str): bool = {
    val ok = uses(r) < LISTED.get(r)
    all {
      r == "day" implies not(inside),
      entered' = if (ok) entered.setBy((r, m), n => n + 1) else entered,
      inside' = (inside or (ok and r == "day")), pass' = pass,
      wronglyTurnedAway' = (wronglyTurnedAway or (not(ok) and uses(r) < LISTED.get(r))),
    }
  }
  action leave(withPass: bool): bool = all {
    inside, inside' = false, pass' = withPass, entered' = entered, wronglyTurnedAway' = wronglyTurnedAway,
  }
  action comeBack = all {
    pass, not(inside), inside' = true, pass' = false, entered' = entered, wronglyTurnedAway' = wronglyTurnedAway,
  }
  action stutter = all { entered' = entered, inside' = inside, pass' = pass, wronglyTurnedAway' = wronglyTurnedAway }

  action step = {
    nondet r = RIGHTS.oneOf()
    nondet m = METHODS.oneOf()
    nondet withPass = Set(true, false).oneOf()
    any { show(r, m), leave(withPass), comeBack, stutter }
  }

  val neverMoreThanListed = RIGHTS.forall(r => uses(r) <= LISTED.get(r))
  val neverTurnedAwayWithUsesLeft = not(wronglyTurnedAway)

  // 前件に届く例
  // 回数券は、同じ券を二度見せても入れる。
  run secondUseTest = init.then(show("bath", "stamp")).then(show("bath", "screen")).expect(uses("bath") == 2)
  // スタンプで入った後、紙の QR では入れない。
  run otherMethodTest =
    init.then(show("day", "stamp")).then(leave(false)).then(show("day", "paper")).expect(uses("day") == 1 and not(inside))
  // 戻り札なら、権利を使わずに戻れる。札は一度しか使えない。
  run comeBackTest =
    init.then(show("day", "paper")).then(leave(true)).then(comeBack).expect(inside and uses("day") == 1 and not(pass))
}
