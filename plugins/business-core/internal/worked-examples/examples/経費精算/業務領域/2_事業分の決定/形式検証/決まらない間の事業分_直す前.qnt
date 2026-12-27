// 金額と、どの支払いの返金かが決まらない間に示す事業分は、後でどの答えになった場合よりも多くならないか（条件を外したもの）。
// 状態、数、捨てたものは「決まらない間の事業分.qnt」と同じである。違うのは、示す事業分の求め方だけである。
//
//   quint verify "決まらない間の事業分_直す前.qnt" --backend=tlc --invariants refundIgnored
//     → 違反。元の支払いが決まらない返金を引かないと、返ってきたお金が経費に残る。
//   quint verify "決まらない間の事業分_直す前.qnt" --backend=tlc --invariants doubtIgnored
//     → 違反。領収書の金額のまま数えると、確定のほうが正しい時に、経費が多い。
//   quint verify "決まらない間の事業分_直す前.qnt" --backend=tlc --invariants oneByOne
//     → 違反。届いた順に、引ける額が多い支払いへ一件ずつ当てると、後の返金で引ける額が足りない。
module undecided_share_before {
  pure val PAYS: Set[int] = Set(1, 2)       // 支払い二件
  pure val REFUNDS: Set[int] = Set(1, 2)    // 元の支払いが決まらない返金二件
  type Answer = { to1: int, to2: int, less: int, private1: int, private2: int }

  var share: int -> int       // 支払いごとの、事業分に決めた金額
  var other: int -> int       // 支払いごとの、私用分に決めた金額
  var doubt: int              // 一件目の支払いの金額と、決まるまで数える金額の差
  var back: int -> int        // 返金の金額
  var maybe: int -> Set[int]  // 返金ごとの、候補の支払い
  var truth: Answer           // 後で分かる答え。返金の元の支払い、一件目の本当の差、返金のうち私用分に当たる額

  pure def max(a: int, b: int): int = if (a > b) a else b
  pure def min(a: int, b: int): int = if (a < b) a else b

  // 支払い二件の事業分から、引く金額をそれぞれ引いた残り。0円より少なくしない。
  pure def left(s: int -> int, cut1: int, cut2: int): int = max(0, s.get(1) - cut1) + max(0, s.get(2) - cut2)
  pure def sentTo(p: int, t1: int, t2: int, b: int -> int): int = (if (t1 == p) b.get(1) else 0) + (if (t2 == p) b.get(2) else 0)

  // 後で分かった答えで求めた、正しい事業分。私用分に当たった返金と差は、事業分から引かない。
  val right = left(share,
    truth.less + sentTo(1, truth.to1, truth.to2, back) - truth.private1,
    sentTo(2, truth.to1, truth.to2, back) - truth.private2)

  action init = {
    nondet s1 = 1.to(4).oneOf() nondet s2 = 0.to(4).oneOf() nondet o1 = 0.to(2).oneOf() nondet o2 = 0.to(2).oneOf()
    nondet d = 0.to(2).oneOf() nondet b1 = 0.to(4).oneOf() nondet b2 = 0.to(4).oneOf()
    nondet m1 = Set(Set(1), Set(2), Set(1, 2)).oneOf() nondet m2 = Set(Set(1), Set(2), Set(1, 2)).oneOf()
    nondet t1 = PAYS.oneOf() nondet t2 = PAYS.oneOf() nondet l = 0.to(2).oneOf()
    nondet p1 = 0.to(2).oneOf() nondet p2 = 0.to(2).oneOf()
    val b = Map(1 -> b1, 2 -> b2)
    all {
      m1.contains(t1), m2.contains(t2), l <= d,
      // 支払いの返金は、払った金額を超えない。私用分に当たる額は、私用分の金額と、引く金額の合計を超えない。
      l + sentTo(1, t1, t2, b) <= s1 + o1, sentTo(2, t1, t2, b) <= s2 + o2,
      p1 <= min(o1, l + sentTo(1, t1, t2, b)), p2 <= min(o2, sentTo(2, t1, t2, b)),
      share' = Map(1 -> s1, 2 -> s2), other' = Map(1 -> o1, 2 -> o2), doubt' = d, back' = b, maybe' = Map(1 -> m1, 2 -> m2),
      truth' = { to1: t1, to2: t2, less: l, private1: p1, private2: p2 },
    }
  }
  action step = all { share' = share, other' = other, doubt' = doubt, back' = back, maybe' = maybe, truth' = truth }

  // 案1：元の支払いが決まらない返金を、決まるまで引かない。
  val refundIgnored = left(share, doubt, 0) <= right
  // 案2：金額の差を、答えが出るまで引かない。返金は、正しい支払いから引けたとする。
  val doubtIgnored = left(share, sentTo(1, truth.to1, truth.to2, back), sentTo(2, truth.to1, truth.to2, back)) <= right
  // 案3：返金を一件ずつ、その時に引ける額が最も多い候補に当てる。同じなら一件目の支払いとする。
  def pick(m: Set[int], b: int, rest1: int, rest2: int): int =
    if (m == Set(2)) 2 else if (m == Set(1) or min(b, rest1) >= min(b, rest2)) 1 else 2
  val oneByOne = {
    val r1 = max(0, share.get(1) - doubt)
    val r2 = share.get(2)
    val a = pick(maybe.get(1), back.get(1), r1, r2)
    val n1 = if (a == 1) max(0, r1 - back.get(1)) else r1
    val n2 = if (a == 2) max(0, r2 - back.get(1)) else r2
    val c = pick(maybe.get(2), back.get(2), n1, n2)
    (if (c == 1) max(0, n1 - back.get(2)) else n1) + (if (c == 2) max(0, n2 - back.get(2)) else n2) <= right
  }
}
