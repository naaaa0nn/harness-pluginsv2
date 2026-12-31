// 貸出機が、記録を読んでから確定するまでの間に、ほかの貸出機の貸出と返却が入っても、決まりが守られるかを調べる。
// 検証する資料：問題設定。注釈は、「決まり」の番号と文で示す。
// 日は、0 と 1 だけにする。日0に貸した蔵書は、日1には期限を過ぎている。貸出停止は、試す間には終わらない。
// 省いたこと：期限と貸出停止の日数、登録の有無（一つの値だけで決まり、順序で変わらない。Go のテストで確かめる）。
module lending {
  // 外す条件。Set() が、今の決まりである。
  type Guard = LockBorrower | OneStatement | OneOnLoan | ReturnedOnce | ClockAfterReadToLend | ClockAfterReadToReturn | NamedReturn
    | RefuseOverdue | RefuseSuspended | LimitBoundary | OverdueFirst | LimitFirst
  type Loan = { id: int, item: int, member: str, at: int, day: int }   // at は貸した時刻、day は貸した日
  // 借りる操作は、Received → BorrowerRead → ItemRead → Decided → 確定。返す操作は、Received → ItemRead → Decided → 確定。
  // 時計は、ItemRead から Decided へ進む時に読む。SuspensionRead は、貸出停止と期限を別の文で読む変異だけが使う。
  type Stage = Idle | Received | SuspensionRead | BorrowerRead | ItemRead | Decided
  type Work = {
    stage: Stage, op: str, member: str, item: int, loan: int,  // loan は、返す要求が指す貸出
    mine: Set[Loan], suspended: bool,                          // 借り手を読んで得た、返していない貸出と、貸出停止か
    open: int,                                                 // 蔵書を読んで得た、返していない貸出。空きなら 0
    at: int, day: int,                                         // 時計を読んだ時刻と日
  }
  type Reply = Lent | Overdue | Suspended | LoanLimit | ItemOnLoan | Returned | ItemNotOnLoan | ItemChanged | Advanced | NoReply

  pure val guards = Set(LockBorrower, OneStatement, OneOnLoan, ReturnedOnce, ClockAfterReadToLend, ClockAfterReadToReturn, NamedReturn,
    RefuseOverdue, RefuseSuspended, LimitBoundary, OverdueFirst, LimitFirst)
  pure val items = Set(1, 2)
  pure val members = Set("A", "B")
  pure val maxLoans = 2                         // 貸出がこの数に達したら、延滞と貸出停止が重なる人のほかは、借りる要求を新しく受けない。先に受けていた分を含めると、もっと増える
  pure val idle: Work = { stage: Idle, op: "", member: "", item: 0, loan: 0, mine: Set(), suspended: false, open: 0, at: 0, day: 0 }
  pure val nothing = { n: 0, op: "", member: "", item: 0, loan: 0, reply: NoReply }

  var off: Set[Guard]
  var others: str -> int                        // この二冊のほかに借りている冊数。返さず、延滞もしない
  var loans: Set[Loan]                          // loan と item_lent の行
  var returned: Set[{ id: int, at: int }]       // item_returned の行
  var suspensions: Set[int]                     // 遅れて返して、借りた人を貸出停止にした貸出
  var now: int                                  // 最後に時計が返した時刻。断る操作では進めず、状態を増やさない
  var day: int
  var work: int -> Work                         // 貸出機ごとの、進めている操作
  var recording: bool                           // last を残すか。検証では残さず、状態を増やさない
  var last: { n: int, op: str, member: str, item: int, loan: int, reply: Reply }   // 最後に答えた操作。n は、答えた数
  var broken: { reply: bool, closedOther: bool }   // 検査用。一度でも起きたか

  // ---- 実装と同じ読み方で、記録から求める ----
  def isOpen(l: Loan): bool = not(returned.exists(r => r.id == l.id))
  def open(i: int): Set[Loan] = loans.filter(l => l.item == i and isOpen(l))
  def openOf(m: str): Set[Loan] = loans.filter(l => l.member == m and isOpen(l))
  def count(m: str): int = others.get(m) + openOf(m).size()
  def isSuspended(m: str): bool = loans.exists(l => l.member == m and suspensions.contains(l.id))

  // ---- 決まりから決まる答え。読んだ記録と、時計を読んだ日から決まる ----
  def borrowerRefusal(w: Work, d: int): Reply =
    // 決まり8：延滞している間は、借りられない。決まり11：延滞、貸出停止、上限の順に伝える。
    if (w.mine.exists(l => l.day < d)) Overdue
    // 決まり9：遅れて返すと、貸出停止の間は借りられない。
    else if (w.suspended) Suspended
    // 決まり1：一人が同時に借りられるのは、10冊までである。
    else if (others.get(w.member) + 1 + w.mine.size() > 10) LoanLimit
    else NoReply

  action start(removed: Set[Guard], machines: Set[int], a: int, record: bool): bool = all {
    off' = removed, others' = Map("A" -> a, "B" -> 0), loans' = Set(), returned' = Set(), suspensions' = Set(), now' = 0, day' = 0,
    work' = machines.mapBy(_ => idle), recording' = record, last' = nothing, broken' = { reply: false, closedOther: false },
  }
  // 今の決まり。条件を外す場合は、このファイルの終わりの module で始める。
  action init = { nondet a = Set(8, 9).oneOf() start(Set(), Set(1, 2), a, false) }
  action keepTables = all { loans' = loans, returned' = returned, suspensions' = suspensions }
  action keepSetting = all { off' = off, others' = others, recording' = recording, day' = day }
  action advanceTo(t: int, w: Work): bool = all {
    work' = work.set(t, w), keepTables, keepSetting, last' = last, broken' = broken,
  }
  def answered(w: Work, r: Reply): { n: int, op: str, member: str, item: int, loan: int, reply: Reply } =
    if (recording) { n: last.n + 1, op: w.op, member: w.member, item: w.item, loan: w.loan, reply: r } else last
  // 何も残さずに答える。wrong は、決まりと違う答えかである。
  action refuse(t: int, r: Reply, wrong: bool): bool = all {
    work' = work.set(t, idle), last' = answered(work.get(t), r), broken' = { ...broken, reply: broken.reply or wrong },
    keepTables, keepSetting, now' = now,
  }

  // ---- 操作 ----
  // 変異：時計を、記録を読む前に読む。
  def clockFirst(op: str): bool = (if (op == "borrow") ClockAfterReadToLend else ClockAfterReadToReturn).in(off)
  action receive(t: int, op: str, m: str, i: int, l: int): bool = all {
    work.get(t).stage == Idle, clockFirst(op) implies now < 9,
    val w = { ...idle, stage: Received, op: op, member: m, item: i, loan: l }
    if (clockFirst(op)) all { advanceTo(t, { ...w, at: now + 1, day: day }), now' = now + 1 } else all { advanceTo(t, w), now' = now },
  }
  action receiveBorrow(t: int, m: str, i: int): bool = receive(t, "borrow", m, i, 0)
  action receiveReturn(t: int, i: int, l: int): bool = receive(t, "return", "", i, l)
  action nextDay = all {
    day == 0, day' = 1, keepTables, off' = off, others' = others, recording' = recording, now' = now, work' = work, broken' = broken,
    last' = if (recording) { ...nothing, n: last.n + 1, op: "advance", reply: Advanced } else last,
  }

  // 借り手をロックできるのは、同じ利用者が借りている操作が、ほかに進んでいない時だけである。返却はロックを見ない。
  def lockableBy(t: int, m: str): bool = LockBorrower.in(off) or work.keys().forall(u =>
    u == t or work.get(u).member != m or work.get(u).stage.in(Set(Idle, Received)))
  def lockable(t: int): bool = lockableBy(t, work.get(t).member)
  // 借り手の期限と貸出停止を、一つの文で読む。
  action readBorrower(t: int): bool = {
    val w = work.get(t)
    all { w.op == "borrow", w.stage == Received, not(OneStatement.in(off)), lockable(t), now' = now,
      advanceTo(t, { ...w, stage: BorrowerRead, mine: openOf(w.member), suspended: isSuspended(w.member) }) }
  }
  // 変異：貸出停止を先の文で、期限を後の文で読む。
  action readSuspensionAlone(t: int): bool = {
    val w = work.get(t)
    all { w.op == "borrow", w.stage == Received, OneStatement.in(off), lockable(t), now' = now,
      advanceTo(t, { ...w, stage: SuspensionRead, suspended: isSuspended(w.member) }) }
  }
  action readLoansAlone(t: int): bool = {
    val w = work.get(t)
    all { w.stage == SuspensionRead, now' = now, advanceTo(t, { ...w, stage: BorrowerRead, mine: openOf(w.member) }) }
  }
  // 蔵書を読む。返していない貸出が二つあれば、後のほうを返す対象にする。
  action readItem(t: int): bool = {
    val w = work.get(t)
    all { w.stage == BorrowerRead or (w.stage == Received and w.op == "return"), now' = now,
      advanceTo(t, { ...w, stage: ItemRead, open: open(w.item).fold(0, (acc, l) => if (l.id > acc) l.id else acc) }) }
  }
  // 時計を読み、読んだ記録だけで判断する。
  action accept(t: int): bool = {
    val w = { ...work.get(t), mine: Set(), suspended: false }   // 確定に使わない値は捨て、状態を増やさない
    if (clockFirst(w.op)) all { advanceTo(t, { ...w, stage: Decided }), now' = now }
    else all { advanceTo(t, { ...w, stage: Decided, at: now + 1, day: day }), now' = now + 1 }
  }
  action decideLend(t: int): bool = {
    val w = work.get(t)
    val d = if (clockFirst("borrow")) w.day else day
    val overdue = w.mine.exists(l => l.day < d) and not(RefuseOverdue.in(off))
    val suspended = w.suspended and not(RefuseSuspended.in(off))
    val held = others.get(w.member) + w.mine.size()
    val full = if (LimitBoundary.in(off)) held > 10 else held >= 10
    val reply = if (OverdueFirst.in(off) and suspended) Suspended
      else if (overdue) Overdue
      else if (suspended) Suspended
      else if (full) { if (LimitFirst.in(off) and w.open != 0) ItemOnLoan else LoanLimit }
      else NoReply
    all { w.op == "borrow", w.stage == ItemRead,
      if (reply != NoReply) refuse(t, reply, reply != borrowerRefusal(w, d))
      else if (w.open != 0) refuse(t, ItemOnLoan, false)
      else accept(t) }
  }
  action decideReturn(t: int): bool = {
    val w = work.get(t)
    all { w.op == "return", w.stage == ItemRead,
      if (w.open == 0) refuse(t, ItemNotOnLoan, false)
      else if (w.open != w.loan and not(NamedReturn.in(off))) refuse(t, ItemChanged, false)
      else accept(t) }
  }
  action confirmLend(t: int): bool = {
    val w = work.get(t)
    val taken = loans.exists(l => l.item == w.item and isOpen(l)) and not(OneOnLoan.in(off))
    all {
      w.stage == Decided, w.op == "borrow",
      if (taken) refuse(t, ItemOnLoan, false)              // 貸出中は一件の一意索引
      else all {
        loans' = loans.union(Set({ id: loans.size() + 1, item: w.item, member: w.member, at: w.at, day: w.day })),
        returned' = returned, suspensions' = suspensions, keepSetting, now' = now, broken' = broken,
        work' = work.set(t, idle), last' = answered(w, Lent),
      },
    }
  }
  action confirmReturn(t: int): bool = {
    val w = work.get(t)
    all {
      w.stage == Decided, w.op == "return",
      if (returned.exists(r => r.id == w.open) and not(ReturnedOnce.in(off))) refuse(t, ItemChanged, false)   // 貸出中の行だけを更新する条件と、item_returned の主キー
      else all {
        loans' = loans, returned' = returned.union(Set({ id: w.open, at: w.at })), keepSetting, now' = now,
        suspensions' = if (loans.exists(l => l.id == w.open and l.day < w.day)) suspensions.union(Set(w.open)) else suspensions,
        work' = work.set(t, idle), last' = answered(w, Returned),
        broken' = { ...broken, closedOther: broken.closedOther or w.open != w.loan },
      },
    }
  }
  // 延滞と貸出停止の両方で断られる借り手。断る順を確かめるために、貸出の件数に達しても要求を受ける。
  def bothRefusals(m: str): bool = isSuspended(m) and openOf(m).exists(l => l.day < day)
  action proceed(t: int): bool = any {
    readBorrower(t), readSuspensionAlone(t), readLoansAlone(t), readItem(t), decideLend(t), decideReturn(t), confirmLend(t), confirmReturn(t),
  }
  // 要求を受けただけでは、時計を先に読む変異のほかは、ほかの貸出機から見て何も変わらない。だから、受けたらすぐに記録を読ませ、状態を増やさない。
  // 遅れて届いた要求は、終わった貸出を指す返却として試す。蔵書の1と2は入れ替えても同じなので、1を先に借りる。
  // 返す要求は、その蔵書のどの貸出も指しうる。一度も貸していなければ 0 を指す。
  action step = {
    val waiting = work.keys().filter(u => work.get(u).stage == Received and not(clockFirst(work.get(u).op)))
    nondet t = (if (waiting == Set()) work.keys() else waiting).oneOf()
    nondet m = members.oneOf()
    nondet i = (if (loans == Set() and work.keys().forall(u => work.get(u).item == 0)) Set(1) else items).oneOf()
    val lent = loans.filter(l => l.item == i).map(l => l.id)
    nondet l = (if (lent == Set()) Set(0) else lent).oneOf()
    if (waiting != Set()) proceed(t)
    else any {
      all { loans.size() < maxLoans or bothRefusals(m), clockFirst("borrow") or lockableBy(t, m), receiveBorrow(t, m, i) },
      receiveReturn(t, i, l), proceed(t), nextDay,
    }
  }

  // ---- 確かめる性質。どれも、残った記録から求める ----
  // 時刻 at に、貸出 l が返されていなかった。
  def openAt(l: Loan, at: int): bool = l.at <= at and not(returned.exists(r => r.id == l.id and r.at <= at))
  // 決まり1：一人が同時に借りられるのは、10冊までである。
  val withinLimit = members.forall(m => count(m) <= 10)
  // 決まり1、7：貸したどの時刻で見ても、10冊までである。冊数が増えるのは貸した時刻だけなので、ほかの時点も超えない。
  val withinLimitInPast = loans.forall(l => others.get(l.member) + loans.filter(x => x.member == l.member and openAt(x, l.at)).size() <= 10)
  // 決まり2：一冊の蔵書を、同時に二人へ貸すことはない。
  val oneLoanPerItem = items.forall(i => open(i).size() <= 1)
  // 決まり3：返せるのは、貸出中の蔵書だけである。一つの貸出は、一度だけ返る。
  val returnedOnce = returned.forall(r => returned.forall(x => x.id == r.id implies x == r))
  // 決まり8、9：貸した時刻に、借り手は延滞も貸出停止も無かった。
  val neverToBlocked = loans.forall(l => not(loans.exists(x => x.member == l.member and x.day < l.day and
    (openAt(x, l.at) or (x.id.in(suspensions) and returned.exists(r => r.id == x.id and r.at <= l.at))))))
  // 決まり11：断る理由が、決まりの順のとおりである。
  val replyAsDecided = not(broken.reply)
  // 決まり12：返す操作は、要求が指す貸出だけを終わらせる。
  val endsNamedLoan = not(broken.closedOther)
  // 返した時刻は、貸した時刻より後である。
  val returnedAfterLent = loans.forall(l => returned.forall(r => r.id == l.id implies l.at < r.at))
  // 一冊の貸出の期間が、記録の上で重ならない。
  val periodsApart = loans.forall(l => loans.forall(x => (x.item == l.item and x != l) implies not(openAt(x, l.at))))

  val asDecided = withinLimit and withinLimitInPast and oneLoanPerItem and returnedOnce and neverToBlocked and replyAsDecided and endsNamedLoan and returnedAfterLent
  // 条件を一つ外したもの。--main oneOff で動かす。
  val offLockBorrower = off == Set(LockBorrower) implies withinLimit
  val offOneStatement = off == Set(OneStatement) implies neverToBlocked
  val offOneOnLoan = off == Set(OneOnLoan) implies oneLoanPerItem
  val offReturnedOnce = off == Set(ReturnedOnce) implies returnedOnce
  val offClockAfterReadToLend = off == Set(ClockAfterReadToLend) implies withinLimitInPast
  // 要求が指す貸出は、要求の前に成立しているので、時計を先に読むだけでは破れない。要求が指す貸出も見なければ、破れる。
  val offClockAfterReadToReturn = off == Set(ClockAfterReadToReturn) implies asDecided
  val offClockAndNamedReturn = off == Set(ClockAfterReadToReturn, NamedReturn) implies returnedAfterLent
  val offNamedReturn = off == Set(NamedReturn) implies endsNamedLoan
  val offRefuseOverdue = off == Set(RefuseOverdue) implies neverToBlocked
  val offRefuseSuspended = off == Set(RefuseSuspended) implies neverToBlocked
  val offLimitBoundary = off == Set(LimitBoundary) implies withinLimit
  val offOverdueFirst = off == Set(OverdueFirst) implies replyAsDecided
  val offLimitFirst = off == Set(LimitFirst) implies replyAsDecided

  // ---- 場面があることを確かめる。無ければ、上の「違反が無い」は何も調べていない ----
  action lend(t: int, m: str, i: int): bool = receiveBorrow(t, m, i).then(readBorrower(t)).then(readItem(t)).then(decideLend(t)).then(confirmLend(t))
  action refused(t: int, m: str, i: int): bool = receiveBorrow(t, m, i).then(readBorrower(t)).then(readItem(t)).then(decideLend(t))
  action giveBack(t: int, i: int, l: int): bool = receiveReturn(t, i, l).then(readItem(t)).then(decideReturn(t)).then(confirmReturn(t))
  // BDD-LENDING-002、003、027：9冊なら借りられて10冊になり、次は上限で断る。先の一冊は残る。
  run limitTest = start(Set(), Set(1, 2), 9, true).then(lend(1, "A", 1)).expect(last.reply == Lent and count("A") == 10)
    .then(refused(1, "A", 2)).expect(last.reply == LoanLimit and open(1).size() == 1 and count("A") == 10)
  // BDD-LENDING-004、005：貸出中の蔵書は、上限に達していなければ貸出中で、達していれば上限で断る。
  run refusalOrderTest = start(Set(), Set(1, 2), 9, true).then(lend(1, "B", 1)).then(refused(1, "A", 1)).expect(last.reply == ItemOnLoan)
    .then(lend(1, "A", 2)).then(refused(1, "A", 1)).expect(last.reply == LoanLimit)
  // BDD-LENDING-007、008、009：返すと空きになって続けて借りられ、空きは返せない。
  run returnThenBorrowTest = start(Set(), Set(1, 2), 9, true).then(lend(1, "A", 1)).then(giveBack(2, 1, 1)).expect(last.reply == Returned and open(1) == Set())
    .then(receiveReturn(2, 1, 1)).then(readItem(2)).then(decideReturn(2)).expect(last.reply == ItemNotOnLoan)
    .then(lend(1, "A", 2)).expect(last.reply == Lent and count("A") == 10)
  // BDD-LENDING-011：二台目は、一台目が確定するまで借り手を読めず、読むと10冊である。
  run sameBorrowerTest = start(Set(), Set(1, 2), 9, true).then(receiveBorrow(1, "A", 1)).then(receiveBorrow(2, "A", 2)).then(readBorrower(1))
    .expect(not(lockable(2))).then(readItem(1)).then(decideLend(1)).then(confirmLend(1)).then(readBorrower(2)).then(readItem(2)).then(decideLend(2)).expect(last.reply == LoanLimit)
  // BDD-LENDING-012：二人とも空きと読んでから、順に確定する。
  run bothSawFreeTest = start(Set(), Set(1, 2), 8, true).then(receiveBorrow(1, "A", 1)).then(receiveBorrow(2, "B", 1)).then(readBorrower(1)).then(readBorrower(2))
    .then(readItem(1)).then(readItem(2)).then(decideLend(1)).then(decideLend(2)).expect(work.keys().forall(t => work.get(t).stage == Decided))
    .then(confirmLend(1)).then(confirmLend(2)).expect(last.reply == ItemOnLoan and loans.size() == 1)
  // BDD-LENDING-013：二台とも同じ貸出を読み、一台目の返却と次の人の貸出の後に、二台目が確定する。
  run staleReturnTest = start(Set(), Set(1, 2), 8, true).then(lend(1, "A", 1)).then(receiveReturn(2, 1, 1)).then(readItem(2)).then(decideReturn(2))
    .then(giveBack(1, 1, 1)).then(lend(1, "B", 1)).then(confirmReturn(2)).expect(last.reply == ItemChanged and open(1).map(l => l.member) == Set("B"))
  // BDD-LENDING-024：二台目は、一台目の返却と次の人の貸出の後に、初めて蔵書を読む。
  run lateReturnTest = start(Set(), Set(1, 2), 8, true).then(lend(1, "A", 1)).then(receiveReturn(2, 1, 1)).then(giveBack(1, 1, 1)).then(lend(1, "B", 1))
    .then(readItem(2)).then(decideReturn(2)).expect(last.reply == ItemChanged and open(1).map(l => l.member) == Set("B"))
  // BDD-LENDING-014、016、018、021：延滞で断り、遅れて返すと、借りた人だけが貸出停止になる。
  run overdueTest = start(Set(), Set(1, 2), 8, true).then(lend(1, "A", 1)).then(nextDay).then(refused(1, "A", 2)).expect(last.reply == Overdue)
    .then(giveBack(1, 1, 1)).expect(suspensions == Set(1)).then(refused(1, "A", 2)).expect(last.reply == Suspended)
    .then(lend(1, "B", 2)).expect(last.reply == Lent)
  // BDD-LENDING-022 の一部：延滞と貸出停止が重なったら、延滞で断る。
  run overdueBeforeSuspensionTest = start(Set(), Set(1, 2), 8, true).then(lend(1, "A", 1)).then(lend(1, "A", 2)).then(nextDay).then(giveBack(1, 1, 1))
    .then(refused(1, "A", 1)).expect(isSuspended("A") and last.reply == Overdue)
  // BDD-LENDING-026：延滞の返却が、借り手を読んだ後か、読む前に確定する。どちらでも貸さない。
  run returnWhileBorrowingTest = start(Set(), Set(1, 2), 8, true).then(lend(1, "A", 1)).then(nextDay).then(receiveBorrow(1, "A", 2)).then(readBorrower(1))
    .then(giveBack(2, 1, 1)).then(readItem(1)).then(decideLend(1)).expect(last.reply == Overdue and loans.size() == 1)
    .then(refused(1, "A", 2)).expect(last.reply == Suspended)
  // BDD-LENDING-028：10冊借りている人の借りる操作が進む前に、一冊が返される。空いた枠で借りられ、貸した時刻に見ても10冊である。
  run returnedBeforeReadTest = start(Set(), Set(1, 2), 9, true).then(lend(1, "A", 1)).then(receiveBorrow(1, "A", 2)).then(giveBack(2, 1, 1))
    .then(readBorrower(1)).then(readItem(1)).then(decideLend(1)).then(confirmLend(1)).expect(last.reply == Lent and count("A") == 10 and withinLimitInPast)
  // 止まらない場面：Bが空きと読んで時計を読んだ後に、Aの貸出と返却が済むと、Bの貸出も成立する。
  // 今は一冊に一件だが、記録の上では、Aの貸出の期間がBの期間に重なる。
  run overlappedPeriodTest = start(Set(), Set(1, 2), 8, true).then(receiveBorrow(2, "B", 1)).then(readBorrower(2)).then(readItem(2)).then(decideLend(2))
    .then(lend(1, "A", 1)).then(giveBack(1, 1, 1)).then(confirmLend(2)).expect(last.reply == Lent and oneLoanPerItem and not(periodsApart))
}
// 条件を一つ外して動かす。一つの action を、検査器が初めの状態と遷移の両方に使えないので、module を分ける。
module oneOff {
  import lending.*
  action initOff = {
    nondet g = guards.exclude(Set(ClockAfterReadToReturn)).oneOf()
    nondet a = Set(8, 9).oneOf()
    start(Set(g), Set(1, 2), a, false)
  }
  action stepOff = step
}
// 返す操作の時計を先に読む変異は、違反が無いことを確かめるので、すべての状態を調べる。ほかの変異と混ぜない。
module clockFirstReturn {
  import lending.*
  action initOff = { nondet a = Set(8, 9).oneOf() start(Set(ClockAfterReadToReturn), Set(1, 2), a, false) }
  action stepOff = step
}
module clockFirstUnnamedReturn {
  import lending.*
  action initOff = { nondet a = Set(8, 9).oneOf() start(Set(ClockAfterReadToReturn, NamedReturn), Set(1, 2), a, false) }
  action stepOff = step
}
