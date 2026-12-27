// 「出なかった」と入力する間に出金の明細が届いても、同じ明細が二度届いても、口座から出たお金を取り違えないか。
// 確かめる決まりと、性質の名前：
//   業務知識「遷移制約」 口座から出た振込は、「出なかった」に戻らない            sentStays
//   業務知識「手配の記録が無い振込を受ける」、永続化 BDD-ADVANCE-SETTLEMENT-029    booksMatchStatement
//   業務知識 状態不変条件1「結果を待っている振込は一件以下」                       oneWaiting
//   業務知識「手配の記録が無い振込を受ける」 申し出の後に出金が届いても、一件である    oneRowPerOrder
//
// 銀行の側の事実（bank）と、アプリの記録（known）を分けた。槙野は、銀行の古い記録を見て「もう出ない」と見誤ることがある。
// 見誤って手配し直せば、二件とも口座から出うる。それは防げないので、起きた時に、出た金額が正しく残ることを調べる。
// 捨てたもの：払い元の答え（「振込の結果と払い元の答え.qnt」で調べる）、口座に戻ること、日付。返す金額は1、振込は三回までとした。
//
//   quint verify "振込の結果の入力と出金の明細.qnt" --backend=tlc --invariants sentStays booksMatchStatement oneWaiting oneRowPerOrder → 違反なし
//   quint test "振込の結果の入力と出金の明細.qnt" → 重なりが起きる例
module result_and_statement {
  // どの決まりを当てるか。
  //   resultFresh     「出なかった」とする時、確定する時点に出金が無いことを確かめる
  //   onceEach        同じ番号の出金は、一度だけ数える
  //   matchesOrders   届いた出金を、同じ立替の、まだ出金の無い振込に結び付ける。無ければ、手配の記録が無い振込として足す
  //   waitsResult     結果を待っている振込がある間は、手配しない
  type Rule = { resultFresh: bool, onceEach: bool, matchesOrders: bool, waitsResult: bool }
  pure val ALL: Rule = { resultFresh: true, onceEach: true, matchesOrders: true, waitsResult: true }
  // bank  none | queued（銀行が受け付けた）| out（出た）| dead（出ない）。known none | waiting | sent | failed
  // slip  結び付いた出金の番号。0 は無い。出金の番号は、銀行の側の振込の番号と同じにした
  type Row = { known: str, slip: int }
  pure val NOS: Set[int] = Set(1, 2, 3)
  var bank: int -> str
  var rows: int -> Row          // アプリの振込の記録
  var arrived: Set[int]         // 届いた出金の番号
  var typing: int               // 「出なかった」と入力している振込。0 は無い
  var wasSent: Set[int]         // 「口座から出た」になったことがある記録（検査のためだけに持つ）

  val free = NOS.filter(i => rows.get(i).known == "none")
  val waitingRows = NOS.filter(i => rows.get(i).known == "waiting")
  val sentTotal = NOS.filter(i => rows.get(i).known == "sent").size()
  pure def least(s: Set[int]): int = s.fold(9, (a, x) => if (x < a) x else a)

  action init = all {
    bank' = NOS.mapBy(_ => "none"), rows' = NOS.mapBy(_ => { known: "none", slip: 0 }), arrived' = Set(), typing' = 0, wasSent' = Set(),
  }
  action keep = all { typing' = typing, wasSent' = wasSent }
  // 返す残りがある間だけ、手配する。銀行にも同じ番号で頼む。
  action order(r: Rule): bool = all {
    r.waitsResult implies waitingRows == Set(), sentTotal < 1, free != Set(),
    nondet i = Set(least(free)).oneOf()
    all { bank.get(i) == "none", rows' = rows.set(i, { known: "waiting", slip: 0 }), bank' = bank.set(i, "queued") },
    arrived' = arrived, keep,
  }
  action bankMoves(i: int, out: bool): bool = all {
    bank.get(i) == "queued", bank' = bank.set(i, if (out) "out" else "dead"), rows' = rows, arrived' = arrived, keep,
  }
  // 槙野が、出金はまだ無いと読んで、「出なかった」と入力し始める。
  action startTyping(i: int): bool = all {
    typing == 0, rows.get(i).known == "waiting", typing' = i, bank' = bank, rows' = rows, arrived' = arrived, wasSent' = wasSent,
  }
  action typed(r: Rule): bool = {
    val ok = not(r.resultFresh) or rows.get(typing).known == "waiting"
    all {
      typing > 0, typing' = 0, rows' = if (ok) rows.set(typing, { ...rows.get(typing), known: "failed" }) else rows,
      bank' = bank, arrived' = arrived, wasSent' = wasSent,
    }
  }
  // 出金の明細が届く。同じ明細がもう一度届くこともある。
  // 同じ金額の振込が二件あると、どちらの出金かは見分けられないので、どちらに結び付くことも試す。
  action statement(r: Rule, n: int): bool = {
    val open = NOS.filter(i => Set("waiting", "failed").contains(rows.get(i).known) and rows.get(i).slip == 0)
    val skip = r.onceEach and arrived.contains(n)
    all {
      bank.get(n) == "out", arrived' = arrived.union(Set(n)), bank' = bank, typing' = typing,
      if (skip) all { rows' = rows, wasSent' = wasSent }
      else {
        nondet i = (if (r.matchesOrders and open != Set()) open else if (free != Set()) Set(least(free)) else NOS).oneOf()
        all { rows' = rows.set(i, { known: "sent", slip: n }), wasSent' = wasSent.union(Set(i)) }
      },
    }
  }
  action stutter = all { bank' = bank, rows' = rows, arrived' = arrived, keep }
  action stepBy(r: Rule): bool = any {
    order(r), typed(r), stutter,
    { nondet i = NOS.oneOf() nondet out = Set(true, false).oneOf() bankMoves(i, out) },
    { nondet i = NOS.oneOf() startTyping(i) }, { nondet n = NOS.oneOf() statement(r, n) },
  }

  action step = stepBy(ALL)
  val sentStays = wasSent.forall(i => rows.get(i).known == "sent")
  // 「口座から出た」と記録した件数は、届いた出金の件数と同じである。
  val booksMatchStatement = sentTotal == arrived.size()
  val oneWaiting = waitingRows.size() <= 1
  // 振込の記録は、銀行に頼んだ振込と同じ数だけある。
  val oneRowPerOrder = NOS.filter(i => rows.get(i).known != "none").size() == NOS.filter(i => bank.get(i) != "none").size()

  // 入力する間に、出金の明細が届く。「口座から出た」のままにする。
  run outWhileTypingTest = init.then(order(ALL)).then(startTyping(1)).then(bankMoves(1, true)).then(statement(ALL, 1)).then(typed(ALL)).expect(rows.get(1).known == "sent")
  // 見誤って「出なかった」とし、手配し直した後に、二件とも出る。二件とも残る。
  run mistakenTest = init.then(order(ALL)).then(startTyping(1)).then(typed(ALL)).then(order(ALL)).then(bankMoves(1, true)).then(bankMoves(2, true))
    .then(statement(ALL, 1)).then(statement(ALL, 2)).expect(sentTotal == 2)
  // 同じ明細が二度届く。
  run sameStatementTest = init.then(order(ALL)).then(bankMoves(1, true)).then(statement(ALL, 1)).then(statement(ALL, 1)).expect(sentTotal == 1)
}
