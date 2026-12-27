// 二つの減額、返金の答えの遅れ、延長の成立が重なっても、返す額が多すぎも少なすぎもしないか。
// 確かめる決まりと、性質の名前：
//   返金と請求の永続化 業務制約「負担額と売上は、確定している事実のすべてから計算した額である」、BDD-REFUND-AND-CHARGE-049  chargeFromAllFacts
//   返金と請求の永続化 業務制約「同じ差を、二度動かさない」、BDD-REFUND-AND-CHARGE-051、BDD-REFUND-AND-CHARGE-052                        neverTooMuch
//   負担額と売上の業務知識「状態不変条件4」                                                              exactWhenSettled、gapHasOwner
//   負担額と売上の業務知識 前提「約束と変更と取り消しの記録」（代金は、成立した中身の一部として知らせる）      neverTooMuch
//
// 減額の処理は、読む一歩と確定する一歩に分けた。カード会社では、動いたことと、答えが届くことを分けた。
// 捨てたもの：サービス料、端数、売上、請求。返金だけを調べる。
//
//   quint verify "減額と返金の重なり.qnt" --backend=tlc --invariants neverTooMuch chargeFromAllFacts exactWhenSettled gapHasOwner
//   quint test "減額と返金の重なり.qnt"
module cuts_and_refunds {
  // 利用料は10。減額Aは1、減額Bは3。延長は2で、代金も2を受け取る。サービス料は捨てた。
  pure val CUT: str -> int = Map("A" -> 1, "B" -> 3)
  type Move = { amount: int, asked: bool, moved: bool, answer: str }   // moved は、カード会社の側で実際に動いたか。answer は "none"、"done"、"failed"

  var facts: Set[str]                 // 確定した減額
  var extended: bool                  // 延長の成立が届いた
  var received: int                   // 「予約の約束」から知らされた、約束の代金
  var reallyPaid: int                 // 借りる人が実際に払った額（検査のためだけに持つ）
  var charge: int                     // いまの負担額
  var reading: str -> { on: bool, charge: int, refunded: int }   // 処理が読んだ値
  var moves: List[Move]

  pure val IDLE = { on: false, charge: 0, refunded: 0 }
  pure def sumOf(ms: List[Move], keep: Move => bool): int = ms.foldl(0, (acc, m) => if (keep(m)) acc + m.amount else acc)
  pure def chargeOf(fs: Set[str], ext: bool): int = 10 + (if (ext) 2 else 0) - fs.fold(0, (acc, f) => acc + CUT.get(f))
  val counted = sumOf(moves, m => m.answer != "failed")
  def withRefund(d: int): List[Move] = if (d > 0) moves.append({ amount: d, asked: false, moved: false, answer: "none" }) else moves

  action init = all {
    facts' = Set(), extended' = false, received' = 10, reallyPaid' = 10, charge' = 10,
    reading' = Map("A" -> IDLE, "B" -> IDLE), moves' = [],
  }
  action keepMoney = all { received' = received, reallyPaid' = reallyPaid }
  action read(f: str): bool = all {
    not(facts.contains(f)), not(reading.get(f).on), reading' = reading.set(f, { on: true, charge: charge, refunded: counted }),
    facts' = facts, extended' = extended, charge' = charge, moves' = moves, keepMoney,
  }
  // 事実、額、返す行を一緒に確定する。reread なら、確定の時点の事実のすべてで計算し直す。
  action commit(f: str, reread: bool): bool = {
    val fs = facts.union(Set(f))
    val c = if (reread) chargeOf(fs, extended) else reading.get(f).charge - CUT.get(f)
    val refunded = if (reread) counted else reading.get(f).refunded
    all {
      reading.get(f).on, reading' = reading.set(f, IDLE), facts' = fs, extended' = extended, charge' = c,
      moves' = withRefund(received - refunded - c), keepMoney,
    }
  }
  // カード会社に頼む。頼んだものは、動くことも動かないこともあり、答えは後から届く。
  action ask(i: int): bool = {
    nondet ok = Set(true, false).oneOf()
    all {
      not(moves[i].asked), moves' = moves.replaceAt(i, { ...moves[i], asked: true, moved: ok }),
      facts' = facts, extended' = extended, charge' = charge, reading' = reading, keepMoney,
    }
  }
  action answer(i: int): bool = all {
    moves[i].asked, moves[i].answer == "none",
    moves' = moves.replaceAt(i, { ...moves[i], answer: if (moves[i].moved) "done" else "failed" }),
    facts' = facts, extended' = extended, charge' = charge, reading' = reading, keepMoney,
  }
  // 窓口係が、残っている差を別の方法で返す。waits なら、答えの無い行を、返している途中として数える。振込は一度で届くとした。
  action bank(waits: bool): bool = {
    val d = received - (if (waits) counted else sumOf(moves, m => m.answer == "done")) - charge
    all {
      moves.length() < 5, d > 0, moves' = moves.append({ amount: d, asked: true, moved: true, answer: "done" }),
      facts' = facts, extended' = extended, charge' = charge, reading' = reading, keepMoney,
    }
  }
  // 延長が成立した。代金と中身が一緒に届く。
  action extend = all {
    not(extended), extended' = true, received' = received + 2, reallyPaid' = reallyPaid + 2, charge' = charge + 2,
    facts' = facts, reading' = reading, moves' = moves,
  }
  // 代金だけが先に届き、中身は後から届く。
  action extendMoneyFirst = all {
    not(extended), received == 10, received' = received + 2, reallyPaid' = reallyPaid + 2,
    extended' = extended, charge' = charge, facts' = facts, reading' = reading, moves' = moves,
  }
  action extendTermsLater = all {
    not(extended), received == 12, extended' = true, charge' = charge + 2,
    received' = received, reallyPaid' = reallyPaid, facts' = facts, reading' = reading, moves' = moves,
  }
  action stutter = all { facts' = facts, extended' = extended, charge' = charge, reading' = reading, moves' = moves, keepMoney }

  action stepWith(reread: bool, waits: bool, together: bool): bool = {
    nondet f = CUT.keys().oneOf()
    any {
      read(f), commit(f, reread), bank(waits), stutter,
      if (together) extend else any { extendMoneyFirst, extendTermsLater },
      all { moves.length() > 0, { nondet i = 0.to(moves.length() - 1).oneOf() any { ask(i), answer(i) } } },
    }
  }

  val trulyRefunded = sumOf(moves, m => m.moved)
  // 動いた返金の合計は、払った額から、確定した事実で決まる負担額を引いた額を超えない。
  val neverTooMuch = trulyRefunded <= reallyPaid - chargeOf(facts, received == 12)
  // 負担額は、確定した事実のすべてから計算した額である。
  val chargeFromAllFacts = charge == chargeOf(facts, extended)
  // すべての答えが届き、残る差も無ければ、返した額はちょうど正しい額である。
  val settled = moves.length() > 0 and moves.select(m => m.answer == "none").length() == 0 and received - counted - charge == 0
  val exactWhenSettled = (settled and (received == 12) == extended) implies trulyRefunded == reallyPaid - chargeOf(facts, extended)

  // 差が残っていれば、できなかった返金がある。窓口係は、その行を見て別の方法で返す。
  val gapHasOwner = received - counted - charge != 0 implies moves.select(m => m.answer == "failed").length() > 0

  action step = stepWith(true, true, true)

  // 前件に届く例

  // BDD-REFUND-AND-CHARGE-049：どちらも元の額を読んだ後に、続けて確定する。
  run bothReadFirstTest = init.then(read("A")).then(read("B")).then(commit("B", true)).then(commit("A", true))
    .expect(charge == 6 and moves.length() == 2 and counted == 4)
  // BDD-REFUND-AND-CHARGE-052：答えが無い間は、振込を拒む。
  run bankWhileWaitingTest = init.then(read("A")).then(commit("A", true)).then(ask(0)).then(bank(true)).fail()
  // できなかったと分かれば、振り込める。
  run failedThenBankTest = init.then(read("B")).then(commit("B", true))
    .then(all { moves' = moves.replaceAt(0, { ...moves[0], asked: true, moved: false }), facts' = facts, extended' = extended, charge' = charge, reading' = reading, keepMoney })
    .then(answer(0)).then(bank(true)).expect(settled and trulyRefunded == 3)
  // 減額を読んだ後に、延長が成立する。
  run extendInBetweenTest = init.then(read("A")).then(extend).then(commit("A", true)).expect(charge == 11 and counted == 1)
}
