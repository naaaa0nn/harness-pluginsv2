// 金額か、どの支払いの返金かが決まらない間に示す事業分と「減りうる額」は、後でどの答えになっても足りるか（条件を外したもの）。
// 前提と、捨てたものは「決まらない間の事業分.qnt」と同じである。違うのは、示す額の求め方だけである。どれも、性質の名前で選ぶ。
//
//   quint verify "決まらない間の事業分_直す前.qnt" --backend=tlc --invariants silent → 違反が見つかる（ほかの二つも同じ）
module undecided_share_before {
  pure val PAYS: Set[int] = Set(1, 2)       // 支払い二件
  pure val REFUNDS: Set[int] = Set(1, 2)    // 元の支払いが決まらない返金二件
  type Answer = { to1: int, to2: int, less: int, private1: int, private2: int }

  var share: int -> int       // 支払いごとの、事業分に決めた金額
  var other: int -> int       // 支払いごとの、私用分に決めた金額
  var doubt: int              // 一件目の支払いの金額と、決まるまで数える金額の差
  var back: int -> int        // 返金の金額
  var maybe: int -> Set[int]  // 返金ごとの、候補の支払い
  var truth: Answer           // 後で分かる答え。返金ごとの、一件目の支払いに当たる額、一件目の本当の差、返金のうち私用分に当たる額

  pure def max(a: int, b: int): int = if (a > b) a else b
  pure def min(a: int, b: int): int = if (a < b) a else b

  // 支払い二件の事業分から、引く金額をそれぞれ引いた残り。0円より少なくしない。
  pure def left(s: int -> int, cut1: int, cut2: int): int = max(0, s.get(1) - cut1) + max(0, s.get(2) - cut2)
  // 二件の返金のうち、一件目の支払いに t1 と t2 を当てた時の、支払い p に当たる額。
  pure def sentTo(p: int, t1: int, t2: int, b: int -> int): int = if (p == 1) t1 + t2 else b.get(1) - t1 + b.get(2) - t2
  // 返金の、一件目の支払いに当てられる額。候補でない支払いには当てない。
  pure def parts(m: Set[int], b: int): Set[int] = if (m == Set(1)) Set(b) else if (m == Set(2)) Set(0) else 0.to(b)

  // 後で分かった答えで求めた、正しい事業分。私用分に当たった返金と差は、事業分から引かない。
  val right = left(share,
    truth.less + sentTo(1, truth.to1, truth.to2, back) - truth.private1,
    sentTo(2, truth.to1, truth.to2, back) - truth.private2)

  action init = {
    nondet s1 = 1.to(3).oneOf() nondet s2 = 0.to(3).oneOf() nondet o1 = 0.to(2).oneOf() nondet o2 = 0.to(2).oneOf()
    nondet d = 0.to(2).oneOf() nondet b1 = 0.to(3).oneOf() nondet b2 = 0.to(3).oneOf()
    nondet m1 = Set(Set(1), Set(2), Set(1, 2)).oneOf() nondet m2 = Set(Set(1), Set(2), Set(1, 2)).oneOf()
    nondet t1 = 0.to(3).oneOf() nondet t2 = 0.to(3).oneOf() nondet l = 0.to(2).oneOf()
    nondet p1 = 0.to(2).oneOf() nondet p2 = 0.to(2).oneOf()
    val b = Map(1 -> b1, 2 -> b2)
    all {
      parts(m1, b1).contains(t1), parts(m2, b2).contains(t2), l <= d,
      // 支払いの返金は、払った金額を超えない。私用分に当たる額は、私用分の金額と、引く金額の合計を超えない。
      l + sentTo(1, t1, t2, b) <= s1 + o1, sentTo(2, t1, t2, b) <= s2 + o2,
      p1 <= min(o1, l + sentTo(1, t1, t2, b)), p2 <= min(o2, sentTo(2, t1, t2, b)),
      share' = Map(1 -> s1, 2 -> s2), other' = Map(1 -> o1, 2 -> o2), doubt' = d, back' = b, maybe' = Map(1 -> m1, 2 -> m2),
      truth' = { to1: t1, to2: t2, less: l, private1: p1, private2: p2 },
    }
  }
  action step = all { share' = share, other' = other, doubt' = doubt, back' = back, maybe' = maybe, truth' = truth }

  def known(p: int): int = Set(1, 2).filter(r => maybe.get(r) == Set(p)).fold(0, (n, r) => n + back.get(r))
  def rest(p: int): int = if (p == 1) max(0, share.get(1) - doubt - known(1)) else max(0, share.get(2) - known(2))
  // 案1：引く先の決まらない返金を、引きも示しもしない。
  val silent = left(share, doubt + known(1), known(2)) <= right
  // 案2：金額の差を、答えが出るまで引かない。返金は、正しい支払いから引けたとする。
  val doubtIgnored = left(share, sentTo(1, truth.to1, truth.to2, back), sentTo(2, truth.to1, truth.to2, back)) <= right
  // 案3：一件の返金は、まるごと一つの候補に当たるとして、減りうる額を求める。
  val wholeOnly = {
    def most(r: int): int = if (maybe.get(r).size() == 1) 0 else min(back.get(r), maybe.get(r).fold(0, (n, p) => max(n, rest(p))))
    left(share, doubt + known(1), known(2)) - most(1) - most(2) <= right
  }
}
