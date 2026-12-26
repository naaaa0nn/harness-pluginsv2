// 離れた二つの入口に入った時刻の差から、別の二人が入ったことに気づけ、同じ人を疑わないか（直した後）。
// 確かめる決まり：入場の精算の業務知識「移動できない時間差の疑い」。
//
// 捨てたもの：回数、顔、二つのほかの入口。一つの権利で、川下口と川上口に一度ずつ入ったとする。
// 時刻は0から8、入口の間の最も短い時間は5とした。同じ人なら、二つの入場は5以上離れている。
// 端末の時計は、-6、0、6のどれかだけずれ、ずれを測る誤差は、端末ごとに1までである。
// 差が、最も短い時間から二台ぶんの誤差の2を引いた、3より小さければ疑う。
//
// **見逃すことと、誤って疑うことを、別々に調べる。** 疑わなければ誤らず、すべて疑えば見逃さないからである。
//
//   neverDoubtSame 同じ人を疑わない
//   findsTogether  別の二人が同時に入れば、必ず疑う
//   findsEveryone  別の二人が入れば、いつ入っても疑う
//
//   quint verify "離れた入口の時間差.qnt" --backend=tlc --invariants neverDoubtSame findsTogether → 違反なし
//   quint verify "離れた入口の時間差.qnt" --backend=tlc --invariants findsEveryone → 違反。歩けるだけの時間を空けて入った二人には、気づけない
module time_gap {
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
  action step = look(WALK - 2, true)

  // 誤った疑い
  val neverDoubtSame = same implies not(doubt)
  // 見逃し
  val findsTogether = not(same) and a == b implies doubt
  val findsEveryone = not(same) implies doubt
}
