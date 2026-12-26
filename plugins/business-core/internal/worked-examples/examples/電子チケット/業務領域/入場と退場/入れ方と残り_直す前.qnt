// 名簿で入れる一つの入口で、入れ方や来場者の端末が何であっても、名簿の残りの回数だけ入れるか（直す前）。
// 権利と入れ方は「入れ方と残り.qnt」と同じである。決め方だけが違う四つの案を並べる。戻り札は、残りに関わらないので省く。
//
//   quint run "入れ方と残り_直す前.qnt" --step=stepPerMethod --invariant=neverMoreThanListed
//     → 違反。画面の QR と紙の QR を別々に数えると、1回の権利で二度入れる。
//   quint run "入れ方と残り_直す前.qnt" --step=stepOncePerTicket --invariant=neverTurnedAwayWithUsesLeft
//     → 違反。同じ券の二度目をすべて断ると、残りのある人が入れない。
//   quint run "入れ方と残り_直す前.qnt" --step=stepOncePerTicket --invariant=neverMoreThanListed
//     → 違反なし。入れすぎないことだけを見ていると、断りすぎに気づけない。
//   quint run "入れ方と残り_直す前.qnt" --step=stepOncePerTicket --invariant=phoneNeverMatters
//     → 違反なし。誤りの理由は、来場者の端末ではなく、数え方にある。
//   quint run "入れ方と残り_直す前.qnt" --step=stepTrustPhone --invariant=phoneNeverMatters
//     → 違反。来場者の画面の「まだ使っていません」を信じると、画面を作り替えれば答えが変わる。
//   quint run "入れ方と残り_直す前.qnt" --step=stepStamp --invariant=phoneNeverMatters
//     → 違反。スタンプは、本部が正しく答えても、それを映す端末を作り替えれば答えが変わる。
//   quint run "入れ方と残り_直す前.qnt" --step=stepStamp --invariant=neverMoreThanListed
//     → 違反。権利の無い人が、スタンプで入る。
//   quint run "入れ方と残り_直す前.qnt" --step=stepStamp --invariant=neverTurnedAwayWithUsesLeft
//     → 違反なし。断られた人の苦情だけを待っていると、払わずに入った人に気づけない。
module one_gate_before {
  pure val RIGHTS: Set[str] = Set("none", "once", "twice")
  pure val METHODS: Set[str] = Set("screen", "paper")
  pure val LISTED: str -> int = Map("none" -> 0, "once" -> 1, "twice" -> 2)

  var entered: (str, str) -> int
  var wronglyTurnedAway: bool
  var swayed: bool

  def uses(r: str): int = METHODS.fold(0, (sum, m) => sum + entered.get((r, m)))

  action init = all { entered' = tuples(RIGHTS, METHODS).mapBy(_ => 0), wronglyTurnedAway' = false, swayed' = false }
  // ok は出した答え、otherwise は、端末が逆の値を示していたときの答えである。
  action decide(r: str, m: str, ok: bool, otherwise: bool): bool = all {
    entered' = if (ok) entered.setBy((r, m), n => n + 1) else entered,
    wronglyTurnedAway' = (wronglyTurnedAway or (not(ok) and uses(r) < LISTED.get(r))),
    swayed' = (swayed or ok != otherwise),
  }

  action step = stepPerMethod
  // 案1：入れ方ごとに、名簿の残りと比べる。
  action stepPerMethod = {
    nondet r = RIGHTS.oneOf()
    nondet m = METHODS.oneOf()
    val ok = entered.get((r, m)) < LISTED.get(r)
    decide(r, m, ok, ok)
  }
  // 案2：一度でも見せた券は、使われた券とみなす。
  action stepOncePerTicket = {
    nondet r = Set("once", "twice").oneOf()
    nondet m = METHODS.oneOf()
    decide(r, m, uses(r) == 0, uses(r) == 0)
  }
  // 案3：入口の記録を見ず、来場者の画面が示す値で決める。
  action stepTrustPhone = {
    nondet r = RIGHTS.oneOf()
    nondet m = METHODS.oneOf()
    nondet says = Set(true, false).oneOf()
    decide(r, m, says, not(says))
  }
  // 案4：スタンプ。本部が残りを正しく答え、来場者の端末がそれを映す。作り替えた端末は、いつも「入れます」と映す。
  action stepStamp = {
    nondet r = RIGHTS.oneOf()
    nondet m = METHODS.oneOf()
    nondet faked = Set(true, false).oneOf()
    val answer = uses(r) < LISTED.get(r)
    decide(r, m, faked or answer, not(faked) or answer)
  }

  val neverMoreThanListed = RIGHTS.forall(r => uses(r) <= LISTED.get(r))
  val neverTurnedAwayWithUsesLeft = not(wronglyTurnedAway)
  val phoneNeverMatters = not(swayed)
}
