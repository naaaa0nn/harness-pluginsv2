// 返しすぎた分を槙野が引き受けた後に、相良が返しても、払い元の答えが変わっても、もう一度返したり、新しい返しすぎを見落としたりしないか（条件を外したもの）。
// 状態、数、捨てたもの、性質と決まりの対応は「引き受けた後の入金.qnt」と同じである。案2と案3は、決まりを一つだけ外した形、案1は二つを外した形である。
// 引き受けた金額を減らす決まりが残っていれば、戻った金額に足しても、案1の違反は起きない。
//
//   quint run "引き受けた後の入金_直す前.qnt" --step=stepWaivedAsReturned --invariant=neverPayWaived
//     → 違反。引き受けた金額を戻った金額に足し、減らさないと、払い元が相良のお金に戻った時に、もう一度返す（状態不変条件4）。
//   quint run "引き受けた後の入金_直す前.qnt" --step=stepAbsorbedStays --invariant=newOverIsAsked
//     → 違反。返しすぎが減っても、引き受けた金額を減らさないと、後で増えた返しすぎを、返してもらう金額に入れない（「引き受けた金額」）。
//   quint run "引き受けた後の入金_直す前.qnt" --step=stepWaiveAsRead --invariant=waivedWhatRemained
//     → 違反。読んだ後に相良の入金があっても、読んだ金額のまま引き受ける（BDD-ADVANCE-SETTLEMENT-027）。
module after_waiving_before {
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
  action step = stepWaivedAsReturned
  // 案1：引き受けた金額を、戻った金額に足し、返しすぎが減っても減らさない。引き受けたら片付いたとみなす形である。
  action stepWaivedAsReturned = moves(true, false, true)
  // 案2：返しすぎが減っても、引き受けた金額を減らさない。
  action stepAbsorbedStays = moves(false, false, true)
  // 案3：確定の時点の金額を確かめ直さない。
  action stepWaiveAsRead = moves(false, true, false)
}
