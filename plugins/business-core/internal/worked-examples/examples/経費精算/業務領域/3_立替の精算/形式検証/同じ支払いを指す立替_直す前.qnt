// 二つか三つの申請が、後から同じ支払いのものだと分かっても、別の支払いだと分かっても、二度返さず、返した事実を失わないか（条件を外したもの）。
// 状態、数、捨てたもの、性質と決まりの対応は「同じ支払いを指す立替.qnt」と同じである。どの案も、決まりを一つだけ外した形である。
//
//   quint run "同じ支払いを指す立替_直す前.qnt" --step=stepCountBoth --invariant=neverPayTwice
//     → 違反。同じ支払いだと分かっても、立替ごとに返すべき金額を数えると、一件の支払いに二度返す（状態不変条件2）。
//   quint run "同じ支払いを指す立替_直す前.qnt" --step=stepCountEarlier --invariant=neverPayTwice
//     → 違反。いつも先に申請された方で数えると、後の方にもう返しているのに、先の方にも返す（「支払いを数える立替」）。
//   quint run "同じ支払いを指す立替_直す前.qnt" --step=stepDropLater --invariant=moneyKept
//     → 違反。まとめた時に後の立替を消すと、その立替に振り込んだ金額も消える（状態不変条件3）。
module two_claims_before {
  type Rule = str                // paid（返した方に数える）| earlier（いつも先に申請された方に数える）| both（どちらにも数える）
  pure val CLAIMS: Set[int] = Set(1, 2, 3)
  // どの立替が、どの支払いのものか。同じ支払いのものは、いちばん先の立替の番号で表す。
  pure def grouped(a: int, b: int, c: int): int -> int = Map(1 -> a, 2 -> b, 3 -> c)
  pure val GROUPS: Set[int -> int] = Set(grouped(1, 2, 3), grouped(1, 1, 3), grouped(1, 2, 1), grouped(1, 2, 2), grouped(1, 1, 1))

  var group: int -> int          // 支払いの確認が答えた、立替ごとの支払い
  var waits: int -> bool         // 結果を待っている振込がある
  var sent: int -> int           // 口座から出た金額
  var back: int -> int           // 相良から入った金額
  var bank: int                  // 口座から実際に出た金額から、入った金額を引いた合計（検査のためだけに持つ）
  var orders: int                // 手配した回数（探索の上限のためだけに持つ）
  var answers: int
  var paidTwice: bool            // 支払いの件数を超える振込を手配した（検査のためだけに持つ）

  def net(i: int): int = sent.get(i) - back.get(i)
  def rank(i: int): int = if (net(i) > 0) 2 else if (waits.get(i)) 1 else 0
  def together(i: int): Set[int] = CLAIMS.filter(j => group.get(j) == group.get(i))
  // 同じ支払いを数える立替。口座から出た方、結果を待っている方、先に申請された方の順に選ぶ。
  def isCounted(i: int, rule: Rule): bool =
    together(i).forall(j => j == i or (rule == "paid" and rank(i) > rank(j)) or ((rule != "paid" or rank(i) == rank(j)) and i < j))
  def due(i: int, rule: Rule): int = if (rule == "both" or isCounted(i, rule)) 1 else 0
  def remains(i: int, rule: Rule): int = due(i, rule) - net(i)
  def netAll(i: int): int = together(i).fold(0, (a, j) => a + net(j))
  def waitingAll(i: int): int = together(i).filter(j => waits.get(j)).size()

  action init = all {
    group' = grouped(1, 2, 3), waits' = CLAIMS.mapBy(i => false), sent' = CLAIMS.mapBy(i => 0), back' = CLAIMS.mapBy(i => 0),
    bank' = 0, orders' = 0, answers' = 0, paidTwice' = false,
  }
  // 「支払いの確認」が、答えを変える。dropLater が真なら、同じだと分かった時に、後の立替の記録を消す。
  action answer(g: int -> int, dropLater: bool): bool = all {
    answers < 3, answers' = answers + 1, g != group, group' = g,
    if (dropLater) all {
      sent' = CLAIMS.mapBy(i => if (g.get(i) == i) sent.get(i) else 0), back' = CLAIMS.mapBy(i => if (g.get(i) == i) back.get(i) else 0),
      waits' = CLAIMS.mapBy(i => g.get(i) == i and waits.get(i)),
    }
    else all { sent' = sent, back' = back, waits' = waits },
    bank' = bank, orders' = orders, paidTwice' = paidTwice,
  }
  action order(i: int, rule: Rule): bool = all {
    orders < 4, orders' = orders + 1, remains(i, rule) > 0, not(waits.get(i)),
    waits' = waits.set(i, true), paidTwice' = (paidTwice or netAll(i) + waitingAll(i) + 1 > 1),
    sent' = sent, back' = back, bank' = bank, group' = group, answers' = answers,
  }
  // 結果が分かる。出たか、出なかったかのどちらかである。
  action result(i: int, out: bool): bool = all {
    waits.get(i), waits' = waits.set(i, false),
    if (out) all { sent' = sent.setBy(i, n => n + 1), bank' = bank + 1 } else all { sent' = sent, bank' = bank },
    back' = back, group' = group, orders' = orders, answers' = answers, paidTwice' = paidTwice,
  }
  // 相良が返す。どちらの立替の分として返すかは、相良が選ぶ。
  action giveBack(i: int): bool = all {
    net(i) > 0, CLAIMS.fold(0, (a, j) => a + back.get(j)) < 2, back' = back.setBy(i, n => n + 1), bank' = bank - 1,
    waits' = waits, sent' = sent, group' = group, orders' = orders, answers' = answers, paidTwice' = paidTwice,
  }
  action stutter = all {
    group' = group, waits' = waits, sent' = sent, back' = back, bank' = bank, orders' = orders, answers' = answers, paidTwice' = paidTwice,
  }
  action moves(rule: Rule, dropLater: bool): bool = {
    nondet i = CLAIMS.oneOf()
    any { { nondet g = GROUPS.oneOf() answer(g, dropLater) }, order(i, rule), result(i, true), result(i, false), giveBack(i), stutter }
  }
  action step = stepCountBoth
  // 案1：同じ支払いだと分かっても、それぞれの立替で返すべき金額を数える。
  action stepCountBoth = moves("both", false)
  // 案2：いつも、先に申請された方で数える。
  action stepCountEarlier = moves("earlier", false)
  // 案3：同じ支払いだと分かったら、後の立替の記録を消す。
  action stepDropLater = moves("paid", true)
  val neverPayTwice = not(paidTwice)
  val moneyKept = CLAIMS.fold(0, (a, i) => a + net(i)) == bank
}
