// 一つの入口で、入れ方が違っても、名簿の残りの回数だけ入れるか（直す前）。
// 権利と入れ方は「入れ方と残り.qnt」と同じである。残りの数え方だけが違う二つの案を並べる。戻り札は、残りに関わらないので省く。
//
//   quint run "入れ方と残り_直す前.qnt" --step=stepPerMethod --invariant=neverMoreThanListed
//     → 違反。スタンプと QR を別々に数えると、1回の権利で二度入れる。
//   quint run "入れ方と残り_直す前.qnt" --step=stepOncePerTicket --invariant=neverTurnedAwayWithUsesLeft
//     → 違反。同じ券の二度目をすべて断ると、残りのある回数券の持ち主が入れない。
//   quint run "入れ方と残り_直す前.qnt" --step=stepOncePerTicket --invariant=neverMoreThanListed
//     → 違反なし。入れすぎないことだけを見ていると、断りすぎに気づけない。
module one_gate_before {
  pure val RIGHTS: Set[str] = Set("day", "bath")
  pure val METHODS: Set[str] = Set("stamp", "screen", "paper")
  pure val LISTED: str -> int = Map("day" -> 1, "bath" -> 2)

  var entered: (str, str) -> int
  var wronglyTurnedAway: bool

  def uses(r: str): int = METHODS.fold(0, (sum, m) => sum + entered.get((r, m)))

  action init = all { entered' = tuples(RIGHTS, METHODS).mapBy(_ => 0), wronglyTurnedAway' = false }
  action decide(r: str, m: str, ok: bool): bool = all {
    entered' = if (ok) entered.setBy((r, m), n => n + 1) else entered,
    wronglyTurnedAway' = (wronglyTurnedAway or (not(ok) and uses(r) < LISTED.get(r))),
  }

  action step = stepPerMethod
  // 案1：入れ方ごとに、名簿の残りと比べる。
  action stepPerMethod = {
    nondet r = RIGHTS.oneOf()
    nondet m = METHODS.oneOf()
    decide(r, m, entered.get((r, m)) < LISTED.get(r))
  }
  // 案2：一度でも見せた券は、使われた券とみなす。
  action stepOncePerTicket = {
    nondet r = RIGHTS.oneOf()
    nondet m = METHODS.oneOf()
    decide(r, m, uses(r) == 0)
  }

  val neverMoreThanListed = RIGHTS.forall(r => uses(r) <= LISTED.get(r))
  val neverTurnedAwayWithUsesLeft = not(wronglyTurnedAway)
}
