// 離れた二つの入口に入った時刻の差から、別の二人が入ったことに気づけ、同じ人を疑わないか（直す前）。
// 数と捨てたものは「離れた入口の時間差.qnt」と同じである。比べ方だけが違う三つの案を並べる。
//
//   quint run "離れた入口の時間差_直す前.qnt" --step=stepRawClock --invariant=neverDoubtSame
//     → 違反。端末の時刻をそのまま比べると、時計のずれだけで、同じ人を疑う。
//   quint run "離れた入口の時間差_直す前.qnt" --step=stepNoMargin --invariant=neverDoubtSame
//     → 違反。ずれを直しても、測る誤差を見込まなければ、急いで歩いた人を疑う。
//   quint run "離れた入口の時間差_直す前.qnt" --step=stepTooNarrow --invariant=findsTogether
//     → 違反。疑うのを差が無いときだけにすると、同時に入った二人を、誤差のために見逃す。
//   quint run "離れた入口の時間差_直す前.qnt" --step=stepTooNarrow --invariant=neverDoubtSame
//     → 違反なし。誤って疑わないことだけを見ていると、見逃しに気づけない。
module time_gap_before {
  pure val WALK: int = 5            // 二つの入口の間の、最も短い時間
  pure val TIMES: Set[int] = 0.to(8)
  pure val DRIFTS: Set[int] = Set(-6, 0, 6)
  pure val ERRORS: Set[int] = Set(-1, 0, 1)
  pure def apart(x: int, y: int): int = if (x > y) x - y else y - x

  var a: int            // 川下口に入った、本当の時刻
  var b: int            // 川上口に入った、本当の時刻
  var same: bool        // 同じ人が入った
  var gapSeen: int      // 比べた時間差
  var doubt: bool

  action look(threshold: int, corrects: bool): bool = {
    nondet x = TIMES.oneOf()
    nondet y = TIMES.oneOf()
    nondet s = Set(true, false).oneOf()
    nondet dx = DRIFTS.oneOf()
    nondet dy = DRIFTS.oneOf()
    nondet ex = ERRORS.oneOf()
    nondet ey = ERRORS.oneOf()
    // 端末が記した時刻から、測ったずれを引く。測ったずれには、誤差がある。
    val seen = apart(x + dx - (if (corrects) dx + ex else 0), y + dy - (if (corrects) dy + ey else 0))
    all { s implies apart(x, y) >= WALK, a' = x, b' = y, same' = s, gapSeen' = seen, doubt' = (seen < threshold) }
  }
  action init = all { a' = 0, b' = WALK, same' = true, gapSeen' = WALK, doubt' = false }
  action step = stepRawClock
  // 案1：時計のずれを直さない。
  action stepRawClock = look(WALK - 2, false)
  // 案2：ずれは直すが、誤差を見込まない。
  action stepNoMargin = look(WALK, true)
  // 案3：直した時刻が同じときだけ疑う。
  action stepTooNarrow = look(1, true)

  // 誤った疑い
  val neverDoubtSame = same implies not(doubt)
  // 見逃し
  val findsTogether = not(same) and a == b implies doubt
}
