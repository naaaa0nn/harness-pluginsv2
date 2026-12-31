// 貸出機が、要求を受けてから確定するまでの間に、ほかの貸出機の貸出と返却が入っても、決まりが守られるかを調べる。
// 検証する資料：問題設定。注釈は、「決まり」の番号と文で示す。
// 日は、0 と 1 だけにする。日0に貸した蔵書は、日1には期限を過ぎている。罰則期間は、試す間には終わらない。
// 省いたこと：期限と罰則期間の日数、登録の有無（一つの値だけで決まり、順序で変わらない。Go のテストで確かめる）。
module lending {
  // 外す条件。Set() が、今の決まりである。
  type Guard = LockBorrower | OneStatement | UniqueNumber | ReturnedOnce | TimeOnLend | TimeOnReturn | TimeOnBorrower
    | RefuseOverdue | RefusePenalty | LimitBoundary | OverdueFirst | LimitFirst
  type Loan = { id: int, item: int, no: int, member: str, day: int }   // no は、その蔵書の何回目の貸出か。UniqueNumber を外すと同じ番号が重なるので、返却は通しの id で指す
  // 借りる操作は、Received → BorrowerRead → ItemRead → 確定。返す操作は、Received → ItemRead → 確定。
  // PenaltyRead は、罰則と貸出を別の文で読む変異だけが使う。
  type Stage = Idle | Received | PenaltyRead | BorrowerRead | ItemRead
  type Work = {
    stage: Stage, op: str, member: str, item: int, day: int,   // day は、操作を始めた日
    late: bool,       // この要求より後に受けた要求の出来事が、同じ蔵書に確定した。時刻を比べることに当たる
    overtaken: bool,  // 検査用。この要求より後に受けた要求の貸出が、同じ蔵書に確定した
    freed: int,       // この借りる要求より後に受けた要求で、同じ借り手が返した貸出の数。時刻を比べることに当たる
    clean: bool,      // PenaltyRead で読んだ答え。罰則が無い
    target: int,      // ItemRead で読んだ値。借りるなら次の貸出の番号、返すなら終わらせる貸出の id
  }
  type Reply = Lent | Overdue | InPenalty | LoanLimit | ItemOnLoan | Returned | ItemNotOnLoan | ItemChanged | BorrowerChanged | Advanced | NoReply

  pure val guards = Set(LockBorrower, OneStatement, UniqueNumber, ReturnedOnce, TimeOnLend, TimeOnReturn, TimeOnBorrower,
    RefuseOverdue, RefusePenalty, LimitBoundary, OverdueFirst, LimitFirst)
  pure val items = Set(1, 2)
  pure val members = Set("A", "B")
  pure val maxLoans = 3                         // 貸出がこの数に達したら、借りる要求を新しく受けない。先に受けていた分を含めると、もっと増える
  pure val idle: Work = { stage: Idle, op: "", member: "", item: 0, day: 0, late: false, overtaken: false, freed: 0, clean: false, target: 0 }
  pure val nothing = { n: 0, op: "", member: "", item: 0, reply: NoReply }

  var off: Set[Guard]
  var others: str -> int                        // この二冊のほかに借りている冊数。返さず、延滞もしない
  var loans: Set[Loan]                          // loan の行
  var returned: Set[int]                        // loan_return の行。貸出を id で指す
  var penalties: Set[int]                       // loan_penalty の行。貸出の id
  var day: int
  var work: int -> Work                         // 貸出機ごとの、進めている操作
  var queue: List[int]                          // 操作を進めている貸出機を、操作を始めた順に並べる
  var recording: bool                           // last を残すか。検証では残さず、状態を増やさない
  var last: { n: int, op: str, member: str, item: int, reply: Reply }   // 最後に答えた操作。n は、答えた数
  // 検査用。一度でも起きたか
  var broken: { reply: bool, blocked: bool, twice: bool, reversed: bool, closedNext: bool, overAtStart: bool }

  // ---- 実装と同じ読み方で、履歴から求める ----
  def isOpen(l: Loan): bool = not(returned.contains(l.id))
  def open(i: int): Set[Loan] = loans.filter(l => l.item == i and isOpen(l))
  def nextNo(i: int): int = loans.filter(l => l.item == i).fold(1, (acc, l) => if (l.no >= acc) l.no + 1 else acc)
  def count(m: str): int = others.get(m) + loans.filter(l => l.member == m and isOpen(l)).size()
  def hasPenalty(m: str): bool = loans.exists(l => l.member == m and penalties.contains(l.id))
  def isOverdue(m: str, d: int): bool = loans.exists(l => l.member == m and isOpen(l) and l.day < d)

  // ---- 決まりから決まる答え。実装の式を使わず、起きたことから書く ----
  def borrowerRefusal(w: Work): Reply = {
    val m = w.member
    val d = w.day
    val mine = loans.filter(l => l.member == m)
    // 決まり12：操作を始めた時刻より後に返した蔵書があれば、ほかのどの理由よりも先に断る。
    if (w.freed > 0) BorrowerChanged
    // 決まり8：延滞している間は、借りられない。決まり11：延滞、罰則期間、上限の順に伝える。
    else if (mine.exists(l => l.day < d and not(l.id.in(returned)))) Overdue
    // 決まり9：遅れて返すと、罰則期間は借りられない。
    else if (mine.map(l => l.id).intersect(penalties).size() > 0) InPenalty
    // 決まり1：一人が同時に借りられるのは、10冊までである。
    else if (others.get(m) + 1 + mine.map(l => l.id).exclude(returned).size() > 10) LoanLimit
    else NoReply
  }

  action start(removed: Set[Guard], machines: Set[int], a: int, record: bool): bool = all {
    off' = removed, others' = Map("A" -> a, "B" -> 0), loans' = Set(), returned' = Set(), penalties' = Set(), day' = 0,
    work' = machines.mapBy(_ => idle), queue' = [], recording' = record, last' = nothing,
    broken' = { reply: false, blocked: false, twice: false, reversed: false, closedNext: false, overAtStart: false },
  }
  // 今の決まり。条件を外す場合は、このファイルの終わりの module で始める。
  action init = { nondet a = Set(8, 9).oneOf() start(Set(), Set(1, 2), a, false) }
  action keepTables = all { loans' = loans, returned' = returned, penalties' = penalties }
  action keepSetting = all { off' = off, others' = others, recording' = recording }
  action advanceTo(t: int, w: Work): bool = all {
    work' = work.set(t, w), keepTables, keepSetting, day' = day, queue' = queue, last' = last, broken' = broken,
  }
  def answered(w: Work, r: Reply): { n: int, op: str, member: str, item: int, reply: Reply } =
    if (recording) { n: last.n + 1, op: w.op, member: w.member, item: w.item, reply: r } else last
  // 何も残さずに答える。wrong は、決まりと違う答えかである。
  action refuse(t: int, r: Reply, wrong: bool): bool = all {
    work' = work.set(t, idle), queue' = queue.select(u => u != t), last' = answered(work.get(t), r),
    broken' = { ...broken, reply: broken.reply or wrong }, keepTables, keepSetting, day' = day,
  }
  // ほかの貸出機が進めている要求に、出来事が確定したことを反映する。giver は、返した貸出の借り手である。貸した時は空にする。
  def afterEvent(t: int, lent: bool, giver: str): int -> Work = {
    val me = work.get(t)
    val earlier = queue.foldl({ found: false, before: Set() }, (acc, u) =>
      if (acc.found or u == t) { ...acc, found: true } else { ...acc, before: acc.before.union(Set(u)) }).before
    work.keys().mapBy(u => {
      val w = work.get(u)
      if (u == t) idle
      else if (w.stage == Idle or not(u.in(earlier))) w
      else {
        val sameItem = w.item == me.item
        { ...w, late: w.late or sameItem, overtaken: w.overtaken or (sameItem and lent and w.op == "return"),
          freed: if (w.op == "borrow" and w.member == giver) w.freed + 1 else w.freed }
      }
    })
  }

  // ---- 操作 ----
  action receive(t: int, op: str, m: str, i: int): bool = all {
    work.get(t).stage == Idle,
    work' = work.set(t, { ...idle, stage: Received, op: op, member: m, item: i, day: day }), queue' = queue.append(t),
    keepTables, keepSetting, day' = day, last' = last, broken' = broken,
  }
  action receiveBorrow(t: int, m: str, i: int): bool = receive(t, "borrow", m, i)
  action receiveReturn(t: int, i: int): bool = receive(t, "return", "", i)
  action nextDay = all {
    day == 0, day' = 1, keepTables, keepSetting, work' = work, queue' = queue, broken' = broken,
    last' = if (recording) { n: last.n + 1, op: "advance", member: "", item: 0, reply: Advanced } else last,
  }

  // 借り手をロックできるのは、同じ利用者が借りている操作が、ほかに進んでいない時だけである。返却はロックを見ない。
  def lockable(t: int): bool = LockBorrower.in(off) or work.keys().forall(u =>
    u == t or work.get(u).member != work.get(t).member or not(work.get(u).stage.in(Set(PenaltyRead, BorrowerRead, ItemRead))))
  // 読んだ履歴 clean（罰則が無い）と、いまの貸出から、借りられるか、断る理由を求める。
  action decideBorrower(t: int, clean: bool): bool = {
    val w = work.get(t)
    val overdue = isOverdue(w.member, w.day) and not(RefuseOverdue.in(off))
    val penalized = not(clean) and not(RefusePenalty.in(off))
    val full = if (LimitBoundary.in(off)) count(w.member) > 10 else count(w.member) >= 10
    val reply = if (w.freed > 0 and not(TimeOnBorrower.in(off))) BorrowerChanged
      else if (OverdueFirst.in(off) and penalized) InPenalty
      else if (overdue) Overdue
      else if (penalized) InPenalty
      else if (full) { if (LimitFirst.in(off) and open(w.item).size() > 0) ItemOnLoan else LoanLimit }
      else NoReply
    if (reply == NoReply) all { reply == NoReply, advanceTo(t, { ...w, stage: BorrowerRead, clean: false }) }
    else all { reply != NoReply, refuse(t, reply, reply != borrowerRefusal(w)) }
  }
  // 借り手の履歴を、一つの文で読む。
  action readBorrower(t: int): bool = all {
    work.get(t).op == "borrow", work.get(t).stage == Received, not(OneStatement.in(off)), lockable(t),
    decideBorrower(t, not(hasPenalty(work.get(t).member))),
  }
  // 変異：罰則を先の文で、貸出を後の文で読む。
  action readPenaltyAlone(t: int): bool = all {
    work.get(t).op == "borrow", work.get(t).stage == Received, OneStatement.in(off), lockable(t),
    advanceTo(t, { ...work.get(t), stage: PenaltyRead, clean: not(hasPenalty(work.get(t).member)) }),
  }
  action readLoansAlone(t: int): bool = all { work.get(t).stage == PenaltyRead, decideBorrower(t, work.get(t).clean) }

  // 蔵書の履歴を、一つの文で読む。
  action readItemToLend(t: int): bool = {
    val w = work.get(t)
    all {
      w.stage == BorrowerRead,
      if (open(w.item).size() > 0) refuse(t, ItemOnLoan, false)
      else if (w.late and not(TimeOnLend.in(off))) refuse(t, ItemChanged, false)
      else advanceTo(t, { ...w, stage: ItemRead, target: nextNo(w.item) }),
    }
  }
  action readItemToReturn(t: int): bool = {
    val w = work.get(t)
    all {
      w.stage == Received, w.op == "return",
      if (open(w.item).size() == 0) refuse(t, ItemNotOnLoan, false)
      else if (w.late and not(TimeOnReturn.in(off))) refuse(t, ItemChanged, false)
      // 返していない貸出が二つあれば、番号の大きいほうを終わらせる。
      else advanceTo(t, { ...w, stage: ItemRead, target: open(w.item).fold(0, (acc, l) => if (l.id > acc) l.id else acc) }),
    }
  }
  action confirmLend(t: int): bool = {
    val w = work.get(t)
    val taken = loans.exists(l => l.item == w.item and l.no == w.target) and not(UniqueNumber.in(off))
    all {
      w.stage == ItemRead, w.op == "borrow",
      if (taken) refuse(t, ItemOnLoan, false)              // loan の主キー (item_id, loan_no)
      else all {
        loans' = loans.union(Set({ id: loans.size() + 1, item: w.item, no: w.target, member: w.member, day: w.day })),
        returned' = returned, penalties' = penalties, keepSetting, day' = day,
        work' = afterEvent(t, true, ""), queue' = queue.select(u => u != t), last' = answered(w, Lent),
        broken' = { ...broken,
          // 操作を始めた日に、延滞か罰則期間に当たる人に貸した。
          blocked: broken.blocked or loans.exists(l => l.member == w.member and l.day < w.day and (isOpen(l) or l.id.in(penalties))),
          reversed: broken.reversed or w.late,
          // 後で返した分も、操作を始めた時刻には借りていた。それを足すと、10冊を超える。
          overAtStart: broken.overAtStart or count(w.member) + w.freed + 1 > 10 },
      },
    }
  }
  action confirmReturn(t: int): bool = {
    val w = work.get(t)
    all {
      w.stage == ItemRead, w.op == "return",
      if (w.target.in(returned) and not(ReturnedOnce.in(off))) refuse(t, ItemChanged, false)   // loan_return の主キー
      else all {
        loans' = loans, returned' = returned.union(Set(w.target)), keepSetting, day' = day,
        penalties' = if (loans.exists(l => l.id == w.target and l.day < w.day)) penalties.union(Set(w.target)) else penalties,
        work' = afterEvent(t, false, loans.filter(l => l.id == w.target).fold("", (_, l) => l.member)), queue' = queue.select(u => u != t), last' = answered(w, Returned),
        broken' = { ...broken, twice: broken.twice or w.target.in(returned),
          reversed: broken.reversed or w.late, closedNext: broken.closedNext or w.overtaken },
      },
    }
  }
  action proceed(t: int): bool = any {
    readBorrower(t), readPenaltyAlone(t), readLoansAlone(t), readItemToLend(t), readItemToReturn(t), confirmLend(t), confirmReturn(t),
  }
  action stepOn(used: Set[int]): bool = {
    nondet t = work.keys().oneOf()
    nondet m = members.oneOf()
    nondet i = used.oneOf()
    any { all { loans.size() < maxLoans, receiveBorrow(t, m, i) }, receiveReturn(t, i), proceed(t), nextDay }
  }
  action step = stepOn(items)

  // ---- 確かめる性質 ----
  // 決まり1：一人が同時に借りられるのは、10冊までである。
  val withinLimit = members.forall(m => count(m) <= 10)
  // 決まり1、12：借りる操作を始めた時刻で見ても、10冊までである。
  val withinLimitAtStart = not(broken.overAtStart)
  // 決まり2：一冊の蔵書を、同時に二人へ貸すことはない。
  val oneLoanPerItem = items.forall(i => open(i).size() <= 1)
  // 決まり3：返せるのは、貸出中の蔵書だけである。一つの貸出は、一度だけ返る。
  val returnedOnce = not(broken.twice)
  // 決まり8、9：延滞している人にも、罰則期間の人にも貸さない。
  val neverToBlocked = not(broken.blocked)
  // 決まり11：断る理由が、決まりの順のとおりである。
  val replyAsDecided = not(broken.reply)
  // 決まり12：蔵書に起きた出来事の時刻は、直前の出来事より前にならない。
  val timeOrdered = not(broken.reversed)
  // 決まり12：返却は、その操作より後の時刻に始まった、次の人の貸出を終わらせない。
  val keepsNextLoan = not(broken.closedNext)

  val asDecided = withinLimit and withinLimitAtStart and oneLoanPerItem and returnedOnce and neverToBlocked and replyAsDecided and timeOrdered and keepsNextLoan
  // 条件を一つ外したもの。--main oneOff で動かす。
  val offLockBorrower = off == Set(LockBorrower) implies withinLimit
  val offOneStatement = off == Set(OneStatement) implies neverToBlocked
  val offUniqueNumber = off == Set(UniqueNumber) implies oneLoanPerItem
  val offReturnedOnce = off == Set(ReturnedOnce) implies returnedOnce
  val offTimeOnLend = off == Set(TimeOnLend) implies timeOrdered
  val offTimeOnReturn = off == Set(TimeOnReturn) implies keepsNextLoan
  val offTimeOnBorrower = off == Set(TimeOnBorrower) implies withinLimitAtStart
  val offRefuseOverdue = off == Set(RefuseOverdue) implies neverToBlocked
  val offRefusePenalty = off == Set(RefusePenalty) implies neverToBlocked
  val offLimitBoundary = off == Set(LimitBoundary) implies withinLimit
  val offOverdueFirst = off == Set(OverdueFirst) implies replyAsDecided
  val offLimitFirst = off == Set(LimitFirst) implies replyAsDecided

  // ---- 場面があることを確かめる。無ければ、上の「違反が無い」は何も調べていない ----
  // BDD-LENDING-002、003、027：9冊なら借りられて10冊になり、次は上限で断る。先の一冊は残る。
  run limitTest = start(Set(), Set(1, 2), 9, true).then(receiveBorrow(1, "A", 1)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1))
    .expect(last.reply == Lent and count("A") == 10)
    .then(receiveBorrow(1, "A", 2)).then(readBorrower(1)).expect(last.reply == LoanLimit and open(1).size() == 1 and count("A") == 10)
  // BDD-LENDING-004、005：貸出中の蔵書は、上限に達していなければ貸出中で、達していれば上限で断る。
  run refusalOrderTest = start(Set(), Set(1, 2), 9, true).then(receiveBorrow(1, "B", 1)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1))
    .then(receiveBorrow(1, "A", 1)).then(readBorrower(1)).then(readItemToLend(1)).expect(last.reply == ItemOnLoan)
    .then(receiveBorrow(1, "A", 2)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1))
    .then(receiveBorrow(1, "A", 1)).then(readBorrower(1)).expect(last.reply == LoanLimit)
  // BDD-LENDING-007、008、009：返すと空きになって続けて借りられ、空きは返せない。
  run returnThenBorrowTest = start(Set(), Set(1, 2), 9, true).then(receiveBorrow(1, "A", 1)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1))
    .then(receiveReturn(2, 1)).then(readItemToReturn(2)).then(confirmReturn(2)).expect(last.reply == Returned and open(1) == Set())
    .then(receiveReturn(2, 1)).then(readItemToReturn(2)).expect(last.reply == ItemNotOnLoan)
    .then(receiveBorrow(1, "A", 2)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1)).expect(last.reply == Lent and count("A") == 10)
  // BDD-LENDING-011：二台目は、一台目が確定するまで借り手を読めず、読むと10冊である。
  run sameBorrowerTest = start(Set(), Set(1, 2), 9, true).then(receiveBorrow(1, "A", 1)).then(receiveBorrow(2, "A", 2)).then(readBorrower(1))
    .expect(not(lockable(2))).then(readItemToLend(1)).then(confirmLend(1)).then(readBorrower(2)).expect(last.reply == LoanLimit)
  // BDD-LENDING-012：二人とも空きと読んでから、順に確定する。
  run bothSawFreeTest = start(Set(), Set(1, 2), 8, true).then(receiveBorrow(1, "A", 1)).then(receiveBorrow(2, "B", 1)).then(readBorrower(1)).then(readBorrower(2))
    .then(readItemToLend(1)).then(readItemToLend(2)).expect(work.keys().forall(t => work.get(t).stage == ItemRead and work.get(t).target == 1))
    .then(confirmLend(1)).then(confirmLend(2)).expect(last.reply == ItemOnLoan and loans.size() == 1)
  // BDD-LENDING-013：二台とも同じ貸出を読み、一台目の返却と次の人の貸出の後に、二台目が確定する。
  run staleReturnTest = start(Set(), Set(1, 2), 8, true).then(receiveBorrow(1, "A", 1)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1))
    .then(receiveReturn(1, 1)).then(receiveReturn(2, 1)).then(readItemToReturn(1)).then(readItemToReturn(2)).then(confirmReturn(1))
    .then(receiveBorrow(1, "B", 1)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1)).then(confirmReturn(2))
    .expect(last.reply == ItemChanged and open(1).map(l => l.member) == Set("B"))
  // BDD-LENDING-024：二台目は、一台目の返却と次の人の貸出の後に、初めて蔵書を読む。
  run lateReturnTest = start(Set(), Set(1, 2), 8, true).then(receiveBorrow(1, "A", 1)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1))
    .then(receiveReturn(2, 1)).then(receiveReturn(1, 1)).then(readItemToReturn(1)).then(confirmReturn(1))
    .then(receiveBorrow(1, "B", 1)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1)).then(readItemToReturn(2))
    .expect(last.reply == ItemChanged and open(1).map(l => l.member) == Set("B"))
  // 止まらない場面：空きの蔵書を返す要求が、先に受けた借りる要求の確定を待たずに届くと、確定した貸出を終わらせる。
  // 時刻の順は正しいので、貸した後に返したことと見分けられない。
  run returnDuringBorrowTest = start(Set(), Set(1, 2), 8, true).then(receiveBorrow(1, "B", 1)).then(receiveReturn(2, 1)).then(readBorrower(1))
    .then(readItemToLend(1)).then(confirmLend(1)).then(readItemToReturn(2)).then(confirmReturn(2)).expect(last.reply == Returned and timeOrdered)
  // BDD-LENDING-014、016、018、021：延滞で断り、遅れて返すと、借りた人だけが罰則期間になる。
  run overdueTest = start(Set(), Set(1, 2), 8, true).then(receiveBorrow(1, "A", 1)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1)).then(nextDay)
    .then(receiveBorrow(1, "A", 2)).then(readBorrower(1)).expect(last.reply == Overdue)
    .then(receiveReturn(1, 1)).then(readItemToReturn(1)).then(confirmReturn(1)).expect(penalties == Set(1))
    .then(receiveBorrow(1, "A", 2)).then(readBorrower(1)).expect(last.reply == InPenalty)
    .then(receiveBorrow(1, "B", 2)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1)).expect(last.reply == Lent)
  // BDD-LENDING-022 の一部：延滞と罰則期間が重なったら、延滞で断る。
  run overdueBeforePenaltyTest = start(Set(), Set(1, 2), 8, true).then(receiveBorrow(1, "A", 1)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1))
    .then(receiveBorrow(1, "A", 2)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1)).then(nextDay)
    .then(receiveReturn(1, 1)).then(readItemToReturn(1)).then(confirmReturn(1))
    .then(receiveBorrow(1, "A", 1)).then(readBorrower(1)).expect(hasPenalty("A") and last.reply == Overdue)
  // BDD-LENDING-026：延滞の返却が、借りる操作の間に確定する。先に始めた返却なら、罰則期間で断る。
  run returnWhileBorrowingTest = start(Set(), Set(1, 2), 8, true).then(receiveBorrow(1, "A", 1)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1)).then(nextDay)
    .then(receiveReturn(2, 1)).then(receiveBorrow(1, "A", 2)).then(readItemToReturn(2)).then(confirmReturn(2))
    .then(readBorrower(1)).expect(last.reply == InPenalty and loans.size() == 1)
  // BDD-LENDING-028：10冊借りている人が借りる操作を始めた後に、別の貸出機で一冊が返される。空いた枠では貸さない。
  run freedAfterStartTest = start(Set(), Set(1, 2), 9, true).then(receiveBorrow(1, "A", 1)).then(readBorrower(1)).then(readItemToLend(1)).then(confirmLend(1))
    .then(receiveBorrow(1, "A", 2)).then(receiveReturn(2, 1)).then(readItemToReturn(2)).then(confirmReturn(2)).expect(count("A") == 9)
    .then(readBorrower(1)).expect(last.reply == BorrowerChanged and count("A") == 9)
}
// 条件を一つ外して動かす。一つの action を、検査器が初めの状態と遷移の両方に使えないので、module を分ける。
module oneOff {
  import lending.*
  action initOff = {
    nondet g = guards.oneOf()
    nondet a = Set(8, 9).oneOf()
    start(Set(g), Set(1, 2), a, false)
  }
  action stepOff = step
}
