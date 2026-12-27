// 二つの申請が、後から同じ支払いのものだと分かっても、別の支払いだと分かっても、二度返さず、返した事実を失わないか（条件を外したもの）。
// 状態、数、捨てたもの、性質と決まりの対応は「同じ支払いを指す二つの立替.qnt」と同じである。どの案も、決まりを一つだけ外した形である。
//
//   quint run "同じ支払いを指す二つの立替_直す前.qnt" --step=stepCountBoth --invariant=neverPayTwice
//     → 違反。同じ支払いだと分かっても、立替ごとに返すべき金額を数えると、一件の支払いに二度返す（状態不変条件2）。
//   quint run "同じ支払いを指す二つの立替_直す前.qnt" --step=stepCountEarlier --invariant=neverPayTwice
//     → 違反。いつも先に申請された方で数えると、後の方にもう返しているのに、先の方にも返す（「支払いを数える立替」）。
//   quint run "同じ支払いを指す二つの立替_直す前.qnt" --step=stepDropLater --invariant=moneyKept
//     → 違反。まとめた時に後の立替を消すと、その立替に振り込んだ金額も消える（状態不変条件3）。
module two_claims_before {
  type Rule = str                // paid（返した方に数える）| earlier（いつも先に申請された方に数える）| both（どちらにも数える）
  pure val CLAIMS: Set[int] = Set(1, 2)

  var same: bool                 // 支払いの確認が、二つは同じ支払いのものだと答えている
  var waits: int -> bool         // 結果を待っている振込がある
  var sent: int -> int           // 口座から出た金額
  var back: int -> int           // 相良から入った金額
  var bank: int                  // 口座から実際に出た金額から、入った金額を引いた合計（検査のためだけに持つ）
  var orders: int                // 手配した回数（探索の上限のためだけに持つ）
  var answers: int
  var paidTwice: bool            // 支払いの件数を超える振込を手配した（検査のためだけに持つ）

  def net(i: int): int = sent.get(i) - back.get(i)
  def rank(i: int): int = if (net(i) > 0) 2 else if (waits.get(i)) 1 else 0
  // 同じ支払いを数える立替。口座から出た方、結果を待っている方、先に申請された方の順に選ぶ。
  def counted(rule: Rule): int = if (rule == "paid" and rank(2) > rank(1)) 2 else 1
  def due(i: int, rule: Rule): int = if (not(same) or rule == "both" or counted(rule) == i) 1 else 0
  def remains(i: int, rule: Rule): int = due(i, rule) - net(i)
  val payments = if (same) 1 else 2
  val waitingSum = CLAIMS.filter(i => waits.get(i)).size()

  action init = all {
    same' = false, waits' = CLAIMS.mapBy(i => false), sent' = CLAIMS.mapBy(i => 0), back' = CLAIMS.mapBy(i => 0),
    bank' = 0, orders' = 0, answers' = 0, paidTwice' = false,
  }
  // 「支払いの確認」が、答えを変える。dropLater が真なら、同じだと分かった時に、後の立替の記録を消す。
  action answer(dropLater: bool): bool = all {
    answers < 3, answers' = answers + 1, same' = not(same),
    if (dropLater and not(same)) all { sent' = sent.set(2, 0), back' = back.set(2, 0), waits' = waits.set(2, false) }
    else all { sent' = sent, back' = back, waits' = waits },
    bank' = bank, orders' = orders, paidTwice' = paidTwice,
  }
  action order(i: int, rule: Rule): bool = all {
    orders < 4, orders' = orders + 1, remains(i, rule) > 0, not(waits.get(i)),
    waits' = waits.set(i, true), paidTwice' = (paidTwice or bank + waitingSum + 1 > payments),
    sent' = sent, back' = back, bank' = bank, same' = same, answers' = answers,
  }
  // 結果が分かる。出たか、出なかったかのどちらかである。
  action result(i: int, out: bool): bool = all {
    waits.get(i), waits' = waits.set(i, false),
    if (out) all { sent' = sent.setBy(i, n => n + 1), bank' = bank + 1 } else all { sent' = sent, bank' = bank },
    back' = back, same' = same, orders' = orders, answers' = answers, paidTwice' = paidTwice,
  }
  // 相良が返す。どちらの立替の分として返すかは、相良が選ぶ。
  action giveBack(i: int): bool = all {
    net(i) > 0, back.get(1) + back.get(2) < 2, back' = back.setBy(i, n => n + 1), bank' = bank - 1,
    waits' = waits, sent' = sent, same' = same, orders' = orders, answers' = answers, paidTwice' = paidTwice,
  }
  action stutter = all {
    same' = same, waits' = waits, sent' = sent, back' = back, bank' = bank, orders' = orders, answers' = answers, paidTwice' = paidTwice,
  }
  action moves(rule: Rule, dropLater: bool): bool = {
    nondet i = CLAIMS.oneOf()
    any { answer(dropLater), order(i, rule), result(i, true), result(i, false), giveBack(i), stutter }
  }
  action step = stepCountBoth
  // 案1：同じ支払いだと分かっても、それぞれの立替で返すべき金額を数える。
  action stepCountBoth = moves("both", false)
  // 案2：いつも、先に申請された方で数える。
  action stepCountEarlier = moves("earlier", false)
  // 案3：同じ支払いだと分かったら、後の立替の記録を消す。
  action stepDropLater = moves("paid", true)
  val neverPayTwice = not(paidTwice)
  val moneyKept = net(1) + net(2) == bank
}
