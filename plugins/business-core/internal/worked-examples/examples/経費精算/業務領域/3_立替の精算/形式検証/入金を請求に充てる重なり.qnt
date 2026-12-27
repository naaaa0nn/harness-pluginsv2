// 一件の入金を、二つの画面から請求に充て、取り消し、充て直しても、入金の金額を超えず、二度戻らず、前の入力で充て直されないか。
// 確かめる決まりと、性質の名前：
//   業務知識 状態不変条件1「一件の入金から充てた合計は、入金の金額を超えない」           withinDeposit
//   業務知識「入金を請求に充てる」 ちょうど使い切る額は受ける                             usesItAll
//   業務知識「入金を請求に充てる」 取り消していない一件は、入金と請求の組に一つまで         oneActive
//   業務知識「入金を請求に充てる」「充てた一件を取り消す」 どちらも、二度届いても一度だけ   onlyWhatWasAnswered
//   業務知識「充てた一件を取り消す」 前の充て方は消えない                                 keepsHistory
//   業務知識「充てた一件を取り消す」 取り消した後は、同じ請求にもう一度充てられる           canApplyAgain
//
// 送った入力は消えず、いつでも、何度でも届く。画面で見てから確定するまでに、ほかの入力が確定することもある。
// 入金は3。請求は二つで、充てる額は1から3のどれか。請求の金額を超えることは拒まないので、請求の金額は置かない。
//
//   quint verify "入金を請求に充てる重なり.qnt" --backend=tlc --invariants withinDeposit onlyWhatWasAnswered oneActive keepsHistory usesItAll canApplyAgain → 違反なし
//   quint test "入金を請求に充てる重なり.qnt" → 重なりと再送が起きる例
module deposits {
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

  action step = stepBy(ALL)
  val withinDeposit = total <= DEPOSIT
  // 請求ごとに、充ててある金額は、初めて受けた「充てる」から、取り消したものを除いた合計と同じ。
  val onlyWhatWasAnswered = CLAIMS.forall(c =>
    sum(rowsOf(c)) == accepted.filter(a => a.claim == c and not(undone.contains(a.id))).fold(0, (s, a) => s + a.amount))
  val oneActive = CLAIMS.forall(c => rowsOf(c).filter(w => w.cancels == 0).size() <= 1)
  val keepsHistory = accepted.forall(a => rows.exists(w => w.id == a.id and w.amount == a.amount))
  val usesItAll = not(refusedAll)
  val canApplyAgain = not(refusedNew)

  pure def ans(i: int, c: str, r: int, n: int, l: int): Answer = { id: i, claim: c, round: r, amount: n, left: l }
  pure def row(i: int, c: str, r: int, n: int): Row = { no: i, id: i, claim: c, round: r, amount: n, cancels: 0 }
  // 二つの請求に、同時に充てる。先の一件だけが成り立つ。
  run bothTest = init.then(answer("C7", 3)).then(answer("C8", 1)).then(apply(ALL, ans(1, "C7", 1, 3, 3)))
    .then(apply(ALL, ans(2, "C8", 1, 1, 3))).expect(sum(rowsOf("C7")) == 3 and sum(rowsOf("C8")) == 0)
  // C8 に充て間違え、取り消して、C7 に充て直す。
  run wrongClaimTest = init.then(answer("C8", 3)).then(apply(ALL, ans(1, "C8", 1, 3, 3))).then(askCancel(row(1, "C8", 1, 3)))
    .then(cancel(ALL, row(1, "C8", 1, 3))).then(answer("C7", 3)).then(apply(ALL, ans(2, "C7", 1, 3, 3)))
    .expect(sum(rowsOf("C7")) == 3 and sum(rowsOf("C8")) == 0 and rows.size() == 2)
  // 取り消した後に、前の「充てる」がもう一度届く。充て直されない。
  run lateApplyTest = init.then(answer("C8", 3)).then(apply(ALL, ans(1, "C8", 1, 3, 3))).then(askCancel(row(1, "C8", 1, 3)))
    .then(cancel(ALL, row(1, "C8", 1, 3))).then(apply(ALL, ans(1, "C8", 1, 3, 3))).expect(total == 0)
  // 同じ請求に金額を直して充て直した後に、前の「取り消す」がもう一度届く。新しい充て方は残る。
  run lateCancelTest = init.then(answer("C7", 3)).then(apply(ALL, ans(1, "C7", 1, 3, 3))).then(askCancel(row(1, "C7", 1, 3)))
    .then(cancel(ALL, row(1, "C7", 1, 3))).then(answer("C7", 2)).then(apply(ALL, ans(2, "C7", 2, 2, 3)))
    .then(cancel(ALL, row(1, "C7", 1, 3))).expect(sum(rowsOf("C7")) == 2)
}
