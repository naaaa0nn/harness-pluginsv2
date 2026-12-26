// 二つの申請が、後から同じ支払いのものだと分かっても、別の支払いだと分かっても、二度返さず、返した事実を失わないか（直した後）。
// 確かめる決まりと、性質の名前：
//   従業員の立替の業務知識 状態不変条件2「一件の支払いは、一つの立替にだけ数える」            neverPayTwice、countedOnce
//   従業員の立替の業務知識 状態不変条件3「振り込んだ金額と戻った金額は、支払いのまとめ方が変わっても残る」  moneyKept
//   従業員の立替の業務知識「支払いを数える立替」                                               neverAskWrongly
//
// 相良が、レジのレシートと、後からもらった手書きの領収書の二枚を申請したと考える。二枚が同じ支払いのものかは、
// 「支払いの確認」が後から答え、答えはまた変わりうる。立替1を、先に申請された方とする。
//
//   neverPayTwice     手配した時に、二つの立替に振り込んだ金額の合計が、支払いの件数を超えない
//   countedOnce       同じ支払いなら、返すべき金額があるのは、どちらか一つの立替だけである
//   moneyKept         二つの立替に残る振込の合計は、口座から実際に動いた合計と同じである
//   neverAskWrongly   二つを合わせて返しすぎていないのに、相良に返してもらうと示さない
//
// 捨てたもの：カードの明細、認めること、日付。どの支払いも金額を1とする。
// 振込は合わせて4回まで、相良からの入金は2回まで、答えが変わるのは3回までとした。
//
//   quint verify "同じ支払いを指す二つの立替.qnt" --backend=tlc --invariants neverPayTwice countedOnce moneyKept neverAskWrongly → 違反なし
//   quint test "同じ支払いを指す二つの立替.qnt" → 二つが重なる例
module two_claims {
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
  action step = moves("paid", false)

  val neverPayTwice = not(paidTwice)
  val moneyKept = net(1) + net(2) == bank

  val countedOnce = same implies CLAIMS.filter(i => due(i, "paid") > 0).size() == 1
  val neverAskWrongly = bank <= payments implies CLAIMS.forall(i => remains(i, "paid") >= 0)

  // 後の方だけに返した後で、同じ支払いだと分かる。先の方には返さない。
  run laterPaidTest = init.then(order(2, "paid")).then(result(2, true)).then(answer(false))
    .expect(due(1, "paid") == 0 and remains(2, "paid") == 0).then(order(1, "paid")).fail()
  // 両方に返した後で、同じ支払いだと分かる。返しすぎは1で、相良が返すと片付く。
  run bothPaidTest = init.then(order(1, "paid")).then(result(1, true)).then(order(2, "paid")).then(result(2, true)).then(answer(false))
    .expect(remains(1, "paid") == 0 and remains(2, "paid") == -1).then(giveBack(2))
    .expect(remains(1, "paid") == 0 and remains(2, "paid") == 0)
  // 返した後で、やはり別の支払いだったと分かる。返す残りが、また現れる。
  run separatedAgainTest = init.then(order(1, "paid")).then(result(1, true)).then(answer(false)).expect(remains(2, "paid") == 0)
    .then(answer(false)).expect(remains(2, "paid") == 1).then(order(2, "paid")).then(result(2, true)).expect(bank == 2)
}
