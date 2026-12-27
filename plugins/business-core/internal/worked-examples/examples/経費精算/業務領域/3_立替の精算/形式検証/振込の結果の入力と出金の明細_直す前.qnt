// 「出なかった」と入力する間に出金の明細が届いても、同じ明細が二度届いても、口座から出たお金を取り違えないか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「振込の結果の入力と出金の明細.qnt」にある。
//
//   quint verify "振込の結果の入力と出金の明細_直す前.qnt" --backend=tlc --step=stepTypedStale --invariants sentStays
//     → 違反。入力している間に出金の明細が届き、「口座から出た」になった振込を、「出なかった」に戻した。
//   quint verify "振込の結果の入力と出金の明細_直す前.qnt" --backend=tlc --step=stepCountsAgain --invariants booksMatchStatement
//     → 違反。同じ出金の明細が二度届き、二件返したことになった。
//   quint verify "振込の結果の入力と出金の明細_直す前.qnt" --backend=tlc --step=stepNeverMatches --invariants oneRowPerOrder
//     → 違反。一度しか振り込んでいないのに記録が二件になり、手配した振込が「結果を待っている」のまま残った。
//   quint verify "振込の結果の入力と出金の明細_直す前.qnt" --backend=tlc --step=stepOrdersAgain --invariants oneWaiting
//     → 違反。結果の分からない振込が二件になった。
module result_and_statement_before {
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

  // 出金が届いた後も、読んだままで「出なかった」とする。
  action stepTypedStale = stepBy({ ...ALL, resultFresh: false })
  // 同じ番号の出金が届くたびに数える。
  action stepCountsAgain = stepBy({ ...ALL, onceEach: false })
  // 届いた出金を、いつも新しい振込として足す。
  action stepNeverMatches = stepBy({ ...ALL, matchesOrders: false })
  // 結果を待つ間にも手配する。
  action stepOrdersAgain = stepBy({ ...ALL, waitsResult: false })
  action step = stepTypedStale
  val sentStays = wasSent.forall(i => rows.get(i).known == "sent")
  // 「口座から出た」と記録した件数は、届いた出金の件数と同じである。
  val booksMatchStatement = sentTotal == arrived.size()
  val oneWaiting = waitingRows.size() <= 1
  // 振込の記録は、銀行に頼んだ振込と同じ数だけある。
  val oneRowPerOrder = NOS.filter(i => rows.get(i).known != "none").size() == NOS.filter(i => bank.get(i) != "none").size()
}
