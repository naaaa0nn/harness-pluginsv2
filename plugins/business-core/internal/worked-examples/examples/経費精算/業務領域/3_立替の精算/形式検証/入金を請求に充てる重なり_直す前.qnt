// 一件の入金を、二つの画面から請求に充て、取り消し、充て直しても、入金の金額を超えず、二度戻らず、前の入力で充て直されないか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「入金を請求に充てる重なり.qnt」にある。
//
//   quint verify "入金を請求に充てる重なり_直す前.qnt" --backend=tlc --step=stepTotalStale --invariants withinDeposit
//     → 違反。二つの画面が、どちらも3残っていると見て、合わせて3より多く充てた。
//   quint verify "入金を請求に充てる重なり_直す前.qnt" --backend=tlc --step=stepLessOnly --invariants usesItAll
//     → 違反。3の入金を、3の請求に充てられなかった。
//   quint verify "入金を請求に充てる重なり_直す前.qnt" --backend=tlc --step=stepAddsAgain --invariants onlyWhatWasAnswered
//     → 違反。充てる入力が二度届き、請求に二度加わった。
//   quint verify "入金を請求に充てる重なり_直す前.qnt" --backend=tlc --step=stepActiveOnly --invariants onlyWhatWasAnswered
//     → 違反。取り消した後に、前の「充てる」がもう一度届き、充て直された。
//   quint verify "入金を請求に充てる重なり_直す前.qnt" --backend=tlc --step=stepPairOnce --invariants canApplyAgain
//     → 違反。取り消した後に、同じ請求へ充て直せなかった。
//   quint verify "入金を請求に充てる重なり_直す前.qnt" --backend=tlc --step=stepCancelsCurrent --invariants onlyWhatWasAnswered
//     → 違反。充て直した後に、前の「取り消す」がもう一度届き、新しい充て方まで取り消した。
//   quint verify "入金を請求に充てる重なり_直す前.qnt" --backend=tlc --step=stepReturnsTwice --invariants onlyWhatWasAnswered
//     → 違反。同じ「取り消す」が二度届き、充てた金額の二倍が戻った。
//   quint verify "入金を請求に充てる重なり_直す前.qnt" --backend=tlc --step=stepErases --invariants keepsHistory
//     → 違反。前にいくら充てていたかが消えた。
//   quint verify "入金を請求に充てる重なり_直す前.qnt" --backend=tlc --step=stepErases --invariants onlyWhatWasAnswered
//     → 違反。行を消すと、何回目かを1から数え直す。取り消した後に届いた前の「充てる」が、充て直された。
module deposits_before {
  // どの決まりを当てるか。
  //   totalFresh    確定する時点の合計が、入金の金額を超えないことを確かめる
  //   equalIsOk     ちょうど使い切ることは受ける
  //   same          もう充てたとみなす行：round 同じ回の行 ｜ active 取り消していない行 ｜ pair 取り消した行も含む ｜ none みなさない
  //   cancelsRound  取り消すのは、見ていた回の行だけ。false なら、いま充ててある行を取り消す
  //   cancelOnce    取り消した行は、もう一度取り消さない
  //   keepsRow      取り消した行を残す。何回目かは、残した行から数える
  type Rule = { totalFresh: bool, equalIsOk: bool, same: str, cancelsRound: bool, cancelOnce: bool, keepsRow: bool }
  pure val ALL: Rule = { totalFresh: true, equalIsOk: true, same: "round", cancelsRound: true, cancelOnce: true, keepsRow: true }
  pure val DEPOSIT = 3
  pure val CLAIMS: Set[str] = Set("C7", "C8")
  pure val ANSWERS = 4                                    // 槙野が充てる回数の上限
  // id は、どの答えから生まれたかを検査で見分けるためだけに持つ。決まりは使わない。
  type Answer = { id: int, claim: str, round: int, amount: int, left: int }
  type Row = { no: int, id: int, claim: str, round: int, amount: int, cancels: int }   // no は、足した順の番号。cancels は、取り消して戻した回数
  var rows: Set[Row]
  var answers: Set[Answer]      // 送った「充てる」。消さないので、いつでも、何度でも届く
  var cancels: Set[Row]         // 送った「取り消す」。取り消す時に見ていた行を持つ。同じく、何度でも届く
  var accepted: Set[Answer]     // 初めて受けた「充てる」（検査のためだけに持つ）
  var undone: Set[int]          // 初めて受けた「取り消す」の相手（検査のためだけに持つ）
  var refusedAll: bool          // 使い切る操作を、余っているのに拒んだ（検査のためだけに持つ）
  var refusedNew: bool          // 取り消した後の新しい充て方を、余っているのに拒んだ（検査のためだけに持つ）
  def sum(s: Set[Row]): int = s.fold(0, (a, w) => a + w.amount * (1 - w.cancels))
  val total = sum(rows)
  def rowsOf(c: str): Set[Row] = rows.filter(w => w.claim == c)

  action init = all { rows' = Set(), answers' = Set(), cancels' = Set(), accepted' = Set(), undone' = Set(), refusedAll' = false, refusedNew' = false }
  // 槙野が、いま充てていない請求と、入金の残りを見て答える。何回目かは、見えている行の次である。
  action answer(c: str, n: int): bool = all {
    answers.size() < ANSWERS, rowsOf(c).forall(w => w.cancels > 0), n <= DEPOSIT - total,
    answers' = answers.union(Set({ id: answers.size() + 1, claim: c, round: rowsOf(c).size() + 1, amount: n, left: DEPOSIT - total })),
    rows' = rows, cancels' = cancels, accepted' = accepted, undone' = undone, refusedAll' = refusedAll, refusedNew' = refusedNew,
  }
  action askCancel(w: Row): bool = all {
    rows.contains(w), w.cancels == 0,
    cancels' = cancels.union(Set(w)),
    rows' = rows, answers' = answers, accepted' = accepted, undone' = undone, refusedAll' = refusedAll, refusedNew' = refusedNew,
  }
  action apply(r: Rule, a: Answer): bool = {
    val left = if (r.totalFresh) DEPOSIT - total else a.left
    val again = rowsOf(a.claim).exists(w => or {
      r.same == "pair", r.same == "round" and w.round == a.round, r.same == "active" and w.cancels == 0,
    })
    val fits = if (r.equalIsOk) a.amount <= left else a.amount < left
    val ok = fits and not(again)
    val room = a.amount <= DEPOSIT - total
    val isNext = a.round == rowsOf(a.claim).size() + 1        // 見てから、この請求の行が変わっていない
    all {
      answers.contains(a),
      rows' = if (ok) rows.union(Set({ no: rows.size() + 1, id: a.id, claim: a.claim, round: a.round, amount: a.amount, cancels: 0 })) else rows,
      accepted' = if (ok) accepted.union(Set(a)) else accepted,
      refusedAll' = (refusedAll or (not(again) and not(fits) and room)),
      refusedNew' = (refusedNew or (again and isNext and room)),
      answers' = answers, cancels' = cancels, undone' = undone,
    }
  }
  action cancel(r: Rule, k: Row): bool = {
    val hit = rowsOf(k.claim).filter(w => and {
      if (r.cancelsRound) w.round == k.round else w.cancels == 0,
      not(r.cancelOnce) or w.cancels == 0, w.cancels < 2,
    })
    all {
      cancels.contains(k),
      rows' = if (r.keepsRow) rows.exclude(hit).union(hit.map(w => { ...w, cancels: w.cancels + 1 })) else rows.exclude(hit),
      undone' = undone.union(Set(k.id)),
      answers' = answers, cancels' = cancels, accepted' = accepted, refusedAll' = refusedAll, refusedNew' = refusedNew,
    }
  }
  action stutter = all { rows' = rows, answers' = answers, cancels' = cancels, accepted' = accepted, undone' = undone, refusedAll' = refusedAll, refusedNew' = refusedNew }
  action stepBy(r: Rule): bool = any {
    { nondet c = CLAIMS.oneOf() nondet n = Set(1, 2, 3).oneOf() answer(c, n) },
    all { rows != Set(), { nondet w = rows.oneOf() askCancel(w) } },
    all { answers != Set(), { nondet a = answers.oneOf() apply(r, a) } },
    all { cancels != Set(), { nondet k = cancels.oneOf() cancel(r, k) } },
    stutter,
  }

  // 読んだ時の残りのまま充てる。
  action stepTotalStale = stepBy({ ...ALL, totalFresh: false })
  // 残りより少ない額だけを受ける。
  action stepLessOnly = stepBy({ ...ALL, equalIsOk: false })
  // 同じ入力がもう一度届いても足す。
  action stepAddsAgain = stepBy({ ...ALL, same: "none" })
  // 取り消していない行がある時だけ、もう充てたとみなす。
  action stepActiveOnly = stepBy({ ...ALL, same: "active" })
  // 入金と請求の組に、一行しか置かない。
  action stepPairOnce = stepBy({ ...ALL, same: "pair" })
  // 何回目かを見ずに、いま充ててある行を取り消す。
  action stepCancelsCurrent = stepBy({ ...ALL, cancelsRound: false })
  // 取り消した行も、もう一度取り消す。
  action stepReturnsTwice = stepBy({ ...ALL, cancelOnce: false })
  // 取り消した行を消す。
  action stepErases = stepBy({ ...ALL, keepsRow: false })
  action step = stepTotalStale
  val withinDeposit = total <= DEPOSIT
  // 請求ごとに、充ててある金額は、初めて受けた「充てる」から、取り消したものを除いた合計と同じ。
  val onlyWhatWasAnswered = CLAIMS.forall(c =>
    sum(rowsOf(c)) == accepted.filter(a => a.claim == c and not(undone.contains(a.id))).fold(0, (s, a) => s + a.amount))
  val oneActive = CLAIMS.forall(c => rowsOf(c).filter(w => w.cancels == 0).size() <= 1)
  val keepsHistory = accepted.forall(a => rows.exists(w => w.id == a.id and w.amount == a.amount))
  val usesItAll = not(refusedAll)
  val canApplyAgain = not(refusedNew)
}
