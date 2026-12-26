// 返しすぎた分を槙野が引き受けた後に、相良が返しても、払い元の答えが変わっても、もう一度返したり、新しい返しすぎを見落としたりしないか（直した後）。
// 確かめる決まりと、性質の名前：
//   従業員の立替の業務知識 状態不変条件4「引き受けた金額は、戻った金額に数えない」           neverPayWaived
//   従業員の立替の業務知識「引き受けた金額」                                              newOverIsAsked
//   立替の精算の永続化 BDD-ADVANCE-SETTLEMENT-027「引き受けると決める前に入金があれば、残りの金額で決め直す」   waivedWhatRemained
//
// 相良に2を返した後から始める。返すべき金額は、「支払いの確認」と「事業分の決定」の答えで、0から2の間で変わる。
// 引き受ける決定は、返しすぎた金額を読む一歩と、確定する一歩に分けた。間に、相良の入金が確定できる。
//
//   neverPayWaived       振り込んだ金額の合計から戻った金額を引いたものが、手配した時に、返すべき金額を超えない
//   newOverIsAsked       返しすぎが増えたら、返してもらう金額も、少なくとも同じだけ増える
//   waivedWhatRemained   引き受けた金額は、決めた時に残っていた返しすぎと同じである
//
// 捨てたもの：振込の結果を待つこと、日数、分けて返してもらう約束、ほかの立替。
// 返すべき金額が変わるのは3回まで、相良の入金は合わせて4まで、もう一度返すのは2回までとした。
//
//   quint verify "引き受けた後の入金.qnt" --backend=tlc --invariants neverPayWaived newOverIsAsked waivedWhatRemained → 違反なし
//   quint test "引き受けた後の入金.qnt" → 引き受けた後に、事実が変わる例
module after_waiving {
  var due: int                   // 返すべき金額
  var paid: int                  // 口座から出た金額
  var returned: int              // 相良から入った金額
  var waived: int                // 槙野が引き受けた金額
  var reading: { busy: bool, over: int }        // 読み終えて、まだ確定していない、引き受ける決定
  var changes: int
  var paidWaived: bool           // 返しすぎる振込をした（検査のためだけに持つ）
  var hidden: bool               // 増えた返しすぎが、返してもらう金額に入らなかった（検査のためだけに持つ）
  var wrongAmount: bool          // 残っていない金額を引き受けた（検査のためだけに持つ）

  pure def overOf(d: int, p: int, r: int): int = if (p - r > d) p - r - d else 0
  val over = overOf(due, paid, returned)
  // 返してもらう金額。
  pure def askOf(o: int, w: int): int = if (o > w) o - w else 0

  action init = all {
    due' = 2, paid' = 2, returned' = 0, waived' = 0, reading' = { busy: false, over: 0 },
    changes' = 0, paidWaived' = false, hidden' = false, wrongAmount' = false,
  }
  // 返すべき金額か、動いたお金が変わる。shrinks が真なら、返しすぎが減った時に、引き受けた金額も同じだけ減らす。
  action becomes(d: int, p: int, r: int, shrinks: bool): bool = {
    val after = overOf(d, p, r)
    val kept = if (shrinks and waived > after) after else waived
    all {
      due' = d, paid' = p, returned' = r, waived' = kept, reading' = reading, wrongAmount' = wrongAmount,
      hidden' = (hidden or (after > over and askOf(after, kept) - askOf(over, waived) < after - over)),
    }
  }
  action dueChanges(d: int, shrinks: bool): bool = all {
    d != due, changes < 3, changes' = changes + 1, paidWaived' = paidWaived, becomes(d, paid, returned, shrinks),
  }
  action moneyComes(n: int, shrinks: bool): bool = all {
    returned + n <= 4, paid > returned, changes' = changes, paidWaived' = paidWaived, becomes(due, paid, returned + n, shrinks),
  }
  // 返す残りがあれば返す。asReturned が真なら、引き受けた金額を、戻った金額に足す。
  action payAgain(asReturned: bool, shrinks: bool): bool = {
    val n = due - (paid - returned - (if (asReturned) waived else 0))
    all {
      n > 0, paid + n <= 6, changes' = changes, paidWaived' = (paidWaived or paid + n - returned > due),
      becomes(due, paid + n, returned, shrinks),
    }
  }
  action keepMoney = all { due' = due, paid' = paid, returned' = returned, changes' = changes, paidWaived' = paidWaived, hidden' = hidden }
  action readWaiver = all { not(reading.busy), over > 0, reading' = { busy: true, over: over }, waived' = waived, wrongAmount' = wrongAmount, keepMoney }
  // 引き受ける決定を確定する。fresh が真なら、確定の時点の金額が読んだ金額と違えば、決めずに、いまの金額を示す。
  action commitWaiver(fresh: bool): bool = all {
    reading.busy, reading' = { busy: false, over: 0 }, keepMoney,
    if (fresh and over != reading.over) all { waived' = waived, wrongAmount' = wrongAmount }
    else all { waived' = reading.over, wrongAmount' = (wrongAmount or over != reading.over) },
  }
  action stutter = all { keepMoney, waived' = waived, reading' = reading, wrongAmount' = wrongAmount }
  action moves(asReturned: bool, shrinks: bool, fresh: bool): bool = any {
    { nondet d = Set(0, 1, 2).oneOf() dueChanges(d, shrinks) },
    { nondet n = Set(1, 2).oneOf() moneyComes(n, shrinks) },
    payAgain(asReturned, shrinks), readWaiver, commitWaiver(fresh), stutter,
  }

  val neverPayWaived = not(paidWaived)
  val newOverIsAsked = not(hidden)
  val waivedWhatRemained = not(wrongAmount)
  action step = moves(false, true, true)

  // 事業のカードだったと分かって返しすぎになり、引き受ける。その後に相良が返しても、返す残りは現れない。
  run returnedAfterWaivingTest = init.then(dueChanges(0, true)).then(readWaiver).then(commitWaiver(true))
    .expect(over == 2 and askOf(over, waived) == 0).then(moneyComes(2, true)).expect(over == 0)
    .then(payAgain(false, true)).fail()
  // 引き受けた後に、やはり相良のお金だったと分かる。もう返してあるので、何も返さない。
  run ownAfterAllTest = init.then(dueChanges(0, true)).then(readWaiver).then(commitWaiver(true)).then(dueChanges(2, true))
    .expect(over == 0).then(payAgain(false, true)).fail()
  // 1を引き受けた後に、返すべき金額がさらに1減る。増えた1だけを、返してもらう金額に示す。
  run moreFoundTest = init.then(dueChanges(1, true)).then(readWaiver).then(commitWaiver(true)).then(dueChanges(0, true))
    .expect(over == 2 and askOf(over, waived) == 1)
  // 2を引き受けた後に、1が戻る。引き受けた金額は1に減り、新しく求める金額は無い。
  run partlyReturnedTest = init.then(dueChanges(0, true)).then(readWaiver).then(commitWaiver(true)).then(moneyComes(1, true))
    .expect(waived == 1 and askOf(over, waived) == 0)
  // 引き受ける決定を読んだ後に、相良の入金がある。決めずに、残りの1を示す。
  run depositInBetweenTest = init.then(dueChanges(0, true)).then(readWaiver).then(moneyComes(1, true)).then(commitWaiver(true))
    .expect(waived == 0 and askOf(over, waived) == 1)
}
