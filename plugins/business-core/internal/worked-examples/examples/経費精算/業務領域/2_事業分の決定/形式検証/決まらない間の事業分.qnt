// 金額か、どの支払いの返金かが決まらない間に示す事業分と「減りうる額」は、後でどの答えになっても足りるか。
// 確かめる決まりと、性質の名前：
//   支払いの分け方の業務知識「経費に数える事業分」、「引く先の決まらない返金で減りうる額」   neverSurprised
//
//   neverSurprised   示す事業分から、示す「減りうる額」を引いた額は、後で分かった答えで求めた事業分より多くない
//
// 捨てたもの：人の名、日付、年、割合、返金が決まった後の決め直し。
// 支払いは二件、返金は二件、事業分と返金は3円まで、私用分と差は2円までとした。一件の返金が、二件の支払いに分かれることを含む。差があるのは、一件目だけとした。
//
//   quint verify "決まらない間の事業分.qnt" --backend=tlc --invariants neverSurprised → 違反なし
//   quint test "決まらない間の事業分.qnt" → 引く先の決まらない返金と、金額の差がある例
module undecided_share {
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

  // 決まりどおりに示す事業分。金額の差と、元の支払いが決まっている返金は引き、引く先の決まらない返金は引かない。
  def known(p: int): int = Set(1, 2).filter(r => maybe.get(r) == Set(p)).fold(0, (n, r) => n + back.get(r))
  val shown = left(share, doubt + known(1), known(2))
  // 決まりどおりに示す、返金 r で減りうる額。返金の金額と、候補の支払いに残っている事業分の合計の、少ないほう。
  def rest(p: int): int = if (p == 1) max(0, share.get(1) - doubt - known(1)) else max(0, share.get(2) - known(2))
  def most(r: int): int = if (maybe.get(r).size() == 1) 0 else min(back.get(r), maybe.get(r).fold(0, (n, p) => n + rest(p)))

  val neverSurprised = shown - most(1) - most(2) <= right

  action given(s1: int, s2: int, d: int, b1: int, b2: int, m1: Set[int], m2: Set[int], t: Answer): bool = all {
    share' = Map(1 -> s1, 2 -> s2), other' = Map(1 -> 0, 2 -> 0), doubt' = d, back' = Map(1 -> b1, 2 -> b2),
    maybe' = Map(1 -> m1, 2 -> m2), truth' = t,
  }
  // 候補が二つの返金。引かずに、1円減りうると示す。
  run oneRefundTest = given(4, 2, 0, 1, 0, Set(1, 2), Set(1), { to1: 1, to2: 0, less: 0, private1: 0, private2: 0 }).expect(shown == 6 and most(1) == 1 and right == 5)
  // 元の支払いが決まっている返金は、当てる内訳を選ぶ前から引く。
  run knownRefundTest = given(4, 2, 0, 1, 0, Set(1), Set(1), { to1: 1, to2: 0, less: 0, private1: 0, private2: 0 }).expect(shown == 5 and most(1) == 0 and right == 5)
  // 金額の差は、引いておく。
  run doubtTest = given(4, 0, 1, 0, 0, Set(1), Set(1), { to1: 0, to2: 0, less: 1, private1: 0, private2: 0 }).expect(shown == 3 and right == 3)
  // 二件の支払いの返金が、まとめて届く。どちらか一件の残りより多く減りうると示す。
  run bundledTest = given(2, 1, 0, 3, 0, Set(1, 2), Set(1), { to1: 2, to2: 0, less: 0, private1: 0, private2: 0 }).expect(shown == 3 and most(1) == 3 and right == 0)
}
