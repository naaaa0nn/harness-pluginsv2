// 貸出機が、読んでから確定するまでの間に、ほかの貸出機の貸出と返却が入っても、決まりが守られるかを調べる。
// 検証する資料：問題設定。注釈は、「決まり」の番号と文で示す。
// 省いたこと：返却期限、登録の有無（一つの値だけで決まり、順序で変わらない。Go のテストで確かめる）。
module lending {
  // 外す条件。Set() が、今の決まりである。
  type Guard = RecheckLimit | RecheckItem | RecheckLoan | LimitBoundary | LimitFirst
  type Loan = { id: int, item: int, member: str }
  // 操作は、読む、確定する、の二歩で行う。読んだ値を、確定するまで持つ。
  // Permitted は、確かめ直すことと残すことを分けた変異（stepSplit）だけが使う。
  type Terminal = Idle
    | BorrowSeen({ member: str, item: int, count: int, free: bool })
    | Permitted({ member: str, item: int, count: int, free: bool })
    | ReturnSeen({ item: int, loan: int })     // loan は、読んだ貸出の番号。0 は空き
  type Reply = Lent | LoanLimit | ItemOnLoan | Returned | ItemNotOnLoan | ItemChanged | NoReply

  pure val guards = Set(RecheckLimit, RecheckItem, RecheckLoan, LimitBoundary, LimitFirst)
  pure val terminals = Set(1, 2)
  pure val items = Set(1, 2)
  pure val members = Set("A", "B")
  pure val maxLoans = 3                         // 貸出がこの数に達したら、新しく読み始めない。同時に読んでいた分を含め、最大4回

  var off: Set[Guard]
  var others: str -> int                        // この二冊のほかに借りている冊数。返さない
  var active: Set[Loan]                         // 貸出中の貸出
  var lentLog: Set[Loan]                        // 検査用。貸した事実
  var returnedLog: Set[int]                     // 検査用。返した貸出の番号
  var terminal: int -> Terminal
  var last: { op: str, member: str, item: int, reply: Reply }   // 最後に確定した操作と答え
  var wrongReply: bool                          // 検査用。決まりと違う答えを返したことがあるか
  var closedOther: bool                         // 検査用。読んだものと違う貸出を終わらせたことがあるか

  def count(m: str): int = others.get(m) + active.filter(l => l.member == m).size()
  def isFree(i: int): bool = active.forall(l => l.item != i)
  def loanOf(i: int): int = active.filter(l => l.item == i).fold(0, (acc, l) => if (l.id > acc) l.id else acc)

  // ---- 決まりから決まる答え。操作の式を使わず、貸した事実と返した事実から書き、操作の答えと比べる ----
  def open(l: Loan): bool = not(returnedLog.contains(l.id))
  def borrowReply(m: str, i: int): Reply =
    // 決まり1：一人が同時に借りられるのは、10冊までである。決まり8：上限に達していれば、貸出中より先に上限で断る。
    if (others.get(m) + 1 + lentLog.filter(l => l.member == m and open(l)).size() > 10) LoanLimit
    // 決まり2：貸せるのは、空きの蔵書だけである。
    else if (lentLog.exists(l => l.item == i and open(l))) ItemOnLoan
    else Lent
  // 決まり3：返せるのは、貸出中の蔵書だけである。
  def returnReply(i: int, seen: int): Reply =
    if (seen == 0) ItemNotOnLoan
    else if (lentLog.exists(l => l.id == seen and l.item == i and open(l))) Returned
    else ItemChanged

  action start(removed: Set[Guard], a: int): bool = all {
    off' = removed, others' = Map("A" -> a, "B" -> 0), active' = Set(), lentLog' = Set(), returnedLog' = Set(),
    terminal' = terminals.mapBy(_ => Idle), last' = { op: "", member: "", item: 0, reply: NoReply },
    wrongReply' = false, closedOther' = false,
  }
  action init = {
    nondet removed = guards.map(g => Set(g)).union(Set(Set())).oneOf()
    nondet a = Set(8, 9, 10).oneOf()
    start(removed, a)
  }

  action see(t: int, seen: Terminal): bool = all {
    terminal.get(t) == Idle, terminal' = terminal.set(t, seen),
    off' = off, others' = others, active' = active, lentLog' = lentLog, returnedLog' = returnedLog,
    last' = last, wrongReply' = wrongReply, closedOther' = closedOther,
  }
  action seeBorrow(t: int, m: str, i: int): bool = all {
    lentLog.size() < maxLoans, see(t, BorrowSeen({ member: m, item: i, count: count(m), free: isFree(i) })),
  }
  action seeReturn(t: int, i: int): bool = see(t, ReturnSeen({ item: i, loan: loanOf(i) }))

  // 渡された冊数 n と空き free で、貸すか断るかを決める。
  action settleBorrow(t: int, m: str, i: int, n: int, free: bool): bool = {
    val withinLimit = if (LimitBoundary.in(off)) n <= 10 else n < 10
    val reply = if (LimitFirst.in(off) and not(free)) ItemOnLoan
      else if (not(withinLimit)) LoanLimit
      else if (not(free)) ItemOnLoan else Lent
    val loan = { id: lentLog.size() + 1, item: i, member: m }
    all {
      active' = if (reply == Lent) active.union(Set(loan)) else active,
      lentLog' = if (reply == Lent) lentLog.union(Set(loan)) else lentLog,
      wrongReply' = (wrongReply or reply != borrowReply(m, i)),
      last' = { op: "borrow", member: m, item: i, reply: reply },
      terminal' = terminal.set(t, Idle), off' = off, others' = others, returnedLog' = returnedLog, closedOther' = closedOther,
    }
  }
  // 確かめ直すことと残すことを、一つの遷移で行う。
  action borrow(t: int): bool = match terminal.get(t) {
    | BorrowSeen(x) => settleBorrow(t, x.member, x.item,
        if (RecheckLimit.in(off)) x.count else count(x.member), if (RecheckItem.in(off)) x.free else isFree(x.item))
    | _ => all { false, stutter }
  }
  // 変異：確かめ直すことと残すことを、二つの遷移に分ける。間に、別の貸出機の確定が入る。
  action recheck(t: int): bool = match terminal.get(t) {
    | BorrowSeen(x) => all {
        terminal' = terminal.set(t, Permitted({ ...x, count: count(x.member), free: isFree(x.item) })),
        off' = off, others' = others, active' = active, lentLog' = lentLog, returnedLog' = returnedLog,
        last' = last, wrongReply' = wrongReply, closedOther' = closedOther,
      }
    | _ => all { false, stutter }
  }
  action borrowAfterRecheck(t: int): bool = match terminal.get(t) {
    | Permitted(x) => settleBorrow(t, x.member, x.item, x.count, x.free)
    | _ => all { false, stutter }
  }
  // 読んだ貸出 seen を、いまの貸出 current と比べ、終わらせるか断るかを決める。
  action settleReturn(t: int, i: int, seen: int, current: int): bool = {
    // 読んだ貸出がまだ続いている時だけ、終わらせる。
    val target = if (seen == 0) 0 else if (RecheckLoan.in(off) or current == seen) current else 0
    val reply = if (seen == 0) ItemNotOnLoan else if (target == 0) ItemChanged else Returned
    all {
      active' = active.filter(l => l.id != target),
      returnedLog' = if (reply == Returned) returnedLog.union(Set(target)) else returnedLog,
      wrongReply' = (wrongReply or reply != returnReply(i, seen)),
      closedOther' = (closedOther or (reply == Returned and target != seen)),
      last' = { op: "return", member: "", item: i, reply: reply },
      terminal' = terminal.set(t, Idle), off' = off, others' = others, lentLog' = lentLog,
    }
  }
  action giveBack(t: int): bool = match terminal.get(t) {
    | ReturnSeen(x) => settleReturn(t, x.item, x.loan, loanOf(x.item))
    | _ => all { false, stutter }
  }
  action stutter = all {
    off' = off, others' = others, active' = active, lentLog' = lentLog, returnedLog' = returnedLog,
    terminal' = terminal, last' = last, wrongReply' = wrongReply, closedOther' = closedOther,
  }
  action step = {
    nondet t = terminals.oneOf()
    nondet m = members.oneOf()
    nondet i = items.oneOf()
    any { seeBorrow(t, m, i), seeReturn(t, i), borrow(t), giveBack(t) }
  }
  // 変異の step。borrow の代わりに、二つに分けた遷移を使う。
  action stepSplit = {
    nondet t = terminals.oneOf()
    nondet m = members.oneOf()
    nondet i = items.oneOf()
    any { seeBorrow(t, m, i), seeReturn(t, i), recheck(t), borrowAfterRecheck(t), giveBack(t) }
  }

  // ---- 確かめる性質 ----
  // 決まり1：一人が同時に借りられるのは、10冊までである。
  val withinLimit = members.forall(m => count(m) <= 10)
  // 決まり2：一冊の蔵書を、同時に二人へ貸すことはない。
  val oneLoanPerItem = tuples(active, active).forall(((a, b)) => a.item == b.item implies a.id == b.id)
  // 決まり3：返せるのは、貸出中の蔵書だけである。返却が終わらせるのは、読んだ貸出だけである。
  val closesOnlySeen = not(closedOther)
  // 決まり7：貸した事実と返した事実を残す。二つから、いま貸出中の貸出が分かる。
  val factsExplainActive = active == lentLog.filter(l => not(returnedLog.contains(l.id)))
  // 決まり1〜3と8：貸すか断るかと、断る理由が、決まりのとおりである。
  val replyAsDecided = not(wrongReply)

  // 今の決まりと、条件を一つ外したもの
  val asDecided = off == Set() implies (withinLimit and oneLoanPerItem and closesOnlySeen and factsExplainActive and replyAsDecided)
  val offRecheckLimit = off == Set(RecheckLimit) implies withinLimit
  val offRecheckItem = off == Set(RecheckItem) implies oneLoanPerItem
  val offRecheckLoan = off == Set(RecheckLoan) implies closesOnlySeen
  val offLimitBoundary = off == Set(LimitBoundary) implies withinLimit
  val offLimitFirst = off == Set(LimitFirst) implies replyAsDecided
  // 条件は外さず、確かめ直すことと残すことを分けたもの。--step stepSplit で動かす。
  val splitLimit = off == Set() implies withinLimit
  val splitItem = off == Set() implies oneLoanPerItem

  // ---- 場面があることを確かめる。無ければ、上の「違反が無い」は何も調べていない ----
  // BDD-LENDING-002、003：9冊なら借りられて10冊になり、次は上限で断る。
  run limitTest = start(Set(), 9).then(seeBorrow(1, "A", 1)).then(borrow(1)).expect(last.reply == Lent and count("A") == 10)
    .then(seeBorrow(1, "A", 2)).then(borrow(1)).expect(last.reply == LoanLimit and count("A") == 10)
  // BDD-LENDING-004、005：貸出中の蔵書は、上限に達していなければ貸出中で、達していれば上限で断る。
  run refusalOrderTest = start(Set(), 9).then(seeBorrow(1, "B", 1)).then(borrow(1))
    .then(seeBorrow(1, "A", 1)).then(borrow(1)).expect(last.reply == ItemOnLoan and count("A") == 9)
    .then(seeBorrow(1, "A", 2)).then(borrow(1)).then(seeBorrow(1, "A", 1)).then(borrow(1)).expect(last.reply == LoanLimit)
  // BDD-LENDING-007、008：返すと空きになり、空きは返せない。
  run returnTest = start(Set(), 8).then(seeBorrow(1, "A", 1)).then(borrow(1)).then(seeReturn(2, 1)).then(giveBack(2))
    .expect(last.reply == Returned and isFree(1)).then(seeReturn(2, 1)).then(giveBack(2)).expect(last.reply == ItemNotOnLoan)
  // BDD-LENDING-009：10冊から一冊返し、続けて一冊借りる。
  run returnThenBorrowTest = start(Set(), 9).then(seeBorrow(1, "A", 1)).then(borrow(1)).then(seeReturn(1, 1)).then(giveBack(1))
    .then(seeBorrow(1, "A", 2)).then(borrow(1)).expect(last.reply == Lent and count("A") == 10)
  // BDD-LENDING-011：二台とも9冊と読んでから、順に確定する。
  run bothSawNineTest = start(Set(), 9).then(seeBorrow(1, "A", 1)).then(seeBorrow(2, "A", 2))
    .expect(terminals.forall(t => match terminal.get(t) { | BorrowSeen(x) => x.count == 9 | _ => false }))
    .then(borrow(1)).then(borrow(2)).expect(last.reply == LoanLimit and count("A") == 10)
  // BDD-LENDING-012：二人とも空きと読んでから、順に確定する。
  run bothSawFreeTest = start(Set(), 8).then(seeBorrow(1, "A", 1)).then(seeBorrow(2, "B", 1))
    .expect(terminals.forall(t => match terminal.get(t) { | BorrowSeen(x) => x.free | _ => false }))
    .then(borrow(1)).then(borrow(2)).expect(last.reply == ItemOnLoan and active.size() == 1)
  // BDD-LENDING-013：二台とも同じ貸出を読み、一台目の返却と次の人の貸出の後に、二台目が確定する。
  run staleReturnTest = start(Set(), 8).then(seeBorrow(1, "A", 1)).then(borrow(1)).then(seeReturn(1, 1)).then(seeReturn(2, 1))
    .then(giveBack(1)).then(seeBorrow(1, "B", 1)).then(borrow(1)).then(giveBack(2))
    .expect(last.reply == ItemChanged and active == Set({ id: 2, item: 1, member: "B" }))
}
