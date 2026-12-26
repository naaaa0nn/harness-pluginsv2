// 一つの立替について、振込の結果が分からない間にも、払い元の答えが変わっても、返しすぎる振込を手配しないか（直す前）。
// 状態、数、捨てたもの、性質と決まりの対応は「振込の結果と払い元の答え.qnt」と同じである。どの案も、決まりを一つだけ外した形である。
//
//   quint run "振込の結果と払い元の答え_直す前.qnt" --step=stepNotYetOut --invariant=neverOverpayByOrder
//     → 違反。口座からまだ出ていないことを「出なかった」と決め、もう一度手配すると、二件とも出る（「振込の結果を確かめる」）。
//   quint run "振込の結果と払い元の答え_直す前.qnt" --step=stepWaitingAsRead --invariant=neverOverpayByOrder
//     → 違反。二つの手配が、どちらも「結果を待つ振込は無い」と読んだまま確定する（BDD-ADVANCE-SETTLEMENT-025）。
//   quint run "振込の結果と払い元の答え_直す前.qnt" --step=stepFactsAsRead --invariant=neverOverpayByOrder
//     → 違反。読んだ後に「事業のカードで払った」と決まっても、読んだ金額のまま手配する（BDD-ADVANCE-SETTLEMENT-026）。
//   quint run "振込の結果と払い元の答え_直す前.qnt" --step=stepOrderUndecided --invariant=neverOrderEarly
//     → 違反。払い元が未定でも、相良の申し出だけで手配する（立替の払い元の業務連携）。
//   quint run "振込の結果と払い元の答え_直す前.qnt" --step=stepUndecidedIsZero --invariant=neverAskUndecidedZero
//     → 違反。返すべき金額が決まらない間を0円とみなすと、返したお金を、決まる前から返しすぎと示す（「返しすぎた金額」）。
//   quint run "振込の結果と払い元の答え_直す前.qnt" --step=stepWaitForever --invariant=someoneCanActNoDeadline
//     → 違反。30日の期限が無いと、払い元の答えが来ない立替が、誰も進められないまま残る（「将来の義務」）。
//   quint run "振込の結果と払い元の答え_直す前.qnt" --step=stepZeroIsClosed --invariant=someoneCanActZeroClosed
//     → 違反。返すべき金額が0円なら終わりとすると、相良が多く戻した分を、誰も返せない（「立替の状態」）。
//   quint run "振込の結果と払い元の答え_直す前.qnt" --step=stepWaitForApproval --invariant=approvedAfterThirty
//     → 違反。30日たっても槙野が認めるのを待つと、返す金額が決まっているのに、振り込む期限が始まらない（「30日たったら、認めたことにする」）。
//   quint run "振込の結果と払い元の答え_直す前.qnt" --step=stepApproveUnneeded --invariant=neverApproveUnneeded
//     → 違反。30日たっただけで認めると、仕事に必要かを槙野が決めていない立替まで返す（「30日たったら、認めたことにする」）。
module transfer_and_payer_before {
  type Order = { amount: int, bank: str, known: str }
  // bank  queued（銀行が受け付けた）| out（口座から出た）| dead（実行されない）| back（振込先に入らず、口座に戻った）
  // known waiting（結果を待っている）| sent（出た）| failed（出なかった）| back（戻ってきた）
  type Reading = { busy: bool, due: int, remains: int, waiting: bool, ready: bool }
  pure val SLOTS: Set[int] = Set(1, 2, 3)
  pure val HANDS: Set[int] = Set(1, 2)          // 重なる二つの手配
  pure val NONE: Order = { amount: 0, bank: "none", known: "none" }
  pure val IDLE: Reading = { busy: false, due: 0, remains: 0, waiting: false, ready: false }

  var payer: str                 // 支払いの確認の答え。own（相良のお金）| business（事業のお金）| unknown（払い元が未定）
  var share: int                 // 相良のお金で払ったときに、返すべき金額
  var needed: bool               // 仕事に必要だと、槙野が決めた
  var thirty: bool               // 払い元を待つ30日がたった。返した後に未定へ戻ると、数え直す
  var aged: bool                 // 申請から30日たった。数え直さない
  var approved: int              // 認めた金額。0 は、まだ認めていない
  var orders: int -> Order
  var returned: int              // 相良から入った金額
  var readings: int -> Reading   // 読み終えて、まだ確定していない手配
  var answers: int               // 払い元の答えが変わった回数（探索の上限のためだけに持つ）
  var corrected: bool            // 金額が変わった（探索の上限のためだけに持つ）
  var overOrdered: bool          // 返しすぎる振込を手配した（検査のためだけに持つ）
  var early: bool                // 待つべきものを待たずに手配した（検査のためだけに持つ）

  // 仕事に必要かが決まらないか、払い元が未定のまま30日たっていなければ、返すべき金額は決まらない。
  pure def openFor(p: str, n: bool, th: bool): bool = not(n) or (p == "unknown" and not(th))
  val undecided = openFor(payer, needed, thirty)
  val due = if (payer == "business") 0 else share
  def sumOf(p: Order => bool): int = SLOTS.fold(0, (s, i) => if (p(orders.get(i))) s + orders.get(i).amount else s)
  val paidKnown = sumOf(o => o.known == "sent") - returned
  // 正なら返す残り、負なら返しすぎ。決まらない間は、どちらも無い。
  val remains = if (undecided) 0 else due - paidKnown
  val waiting = SLOTS.exists(i => orders.get(i).known == "waiting")
  // 返すべき金額が0円の立替に残りがあるのは、相良が多く戻した時だけである。その分は、認め直さなくても返せる。
  val ready = not(undecided) and (approved == due or due == 0)
  val free = SLOTS.filter(i => orders.get(i) == NONE)

  action init = { nondet s = Set(1, 2).oneOf() nondet n = Set(true, false).oneOf() initWith(s, n) }
  action initWith(s: int, n: bool): bool = all {
    payer' = "unknown", share' = s, needed' = n, thirty' = false, aged' = false, approved' = 0,
    orders' = SLOTS.mapBy(i => NONE), returned' = 0, readings' = HANDS.mapBy(h => IDLE),
    answers' = 0, corrected' = false, overOrdered' = false, early' = false,
  }
  action keepFacts = all { payer' = payer, share' = share, needed' = needed, answers' = answers, corrected' = corrected }
  action keepTime = all { thirty' = thirty, aged' = aged }
  action keepMoney = all { orders' = orders, returned' = returned, overOrdered' = overOrdered, early' = early }

  // 申請から30日たった後は、返すべき金額が決まるか変わるたびに、その金額を認めたことにする。
  def approvedWith(p: str, s: int, n: bool, th: bool, ag: bool): int =
    if (ag and p != "business" and not(openFor(p, n, th))) s else approved
  action answer(p: str): bool = {
    val th = if (p == "unknown" and paidKnown > 0) false else thirty
    all {
      p != payer, answers < 3, payer' = p, answers' = answers + 1, share' = share, needed' = needed, corrected' = corrected,
      thirty' = th, aged' = aged, keepMoney, approved' = approvedWith(p, share, needed, th, aged), readings' = readings,
    }
  }
  // 槙野が、仕事に必要だと決める。
  action decideNeeded = all {
    not(needed), needed' = true, payer' = payer, share' = share, answers' = answers, corrected' = corrected,
    keepTime, keepMoney, approved' = approvedWith(payer, share, true, thirty, aged), readings' = readings,
  }
  // 店の返金や、金額の書き誤りの訂正で、返すべき金額が変わる。
  action correct = all {
    not(corrected), corrected' = true, share' = 3 - share, payer' = payer, needed' = needed, answers' = answers,
    keepTime, keepMoney, approved' = approvedWith(payer, 3 - share, needed, thirty, aged), readings' = readings,
  }
  action thirtyDaysPass = all {
    not(thirty), thirty' = true, aged' = true, keepFacts, keepMoney,
    approved' = approvedWith(payer, share, needed, true, true), readings' = readings,
  }
  action approve = all { not(undecided), due > 0, approved != due, approved' = due, keepFacts, keepTime, keepMoney, readings' = readings }

  action readOrder(h: int, zeroCloses: bool, waitsAnswer: bool): bool = all {
    not(readings.get(h).busy),
    if (waitsAnswer) all { ready, remains > 0 } else due > paidKnown,
    not(waiting),
    not(zeroCloses and due == 0),
    readings' = readings.set(h, { busy: true, due: due, remains: remains, waiting: waiting, ready: ready }),
    keepFacts, keepTime, keepMoney, approved' = approved,
  }
  // 手配を確定する一歩。freshX が真なら確定の時点の値、偽なら読んだ値で判定する。合わなければ、何も手配しない。
  action commitOrder(h: int, freshWaiting: bool, freshFacts: bool, waitsAnswer: bool): bool = {
    val r = readings.get(h)
    val sum = if (not(waitsAnswer)) due - paidKnown else if (freshFacts) remains else r.remains
    all {
      r.busy, free != Set(), readings' = readings.set(h, IDLE), keepFacts, keepTime, returned' = returned, approved' = approved,
      if ((if (freshWaiting) waiting else r.waiting) or (sum <= 0) or (freshFacts and waitsAnswer and (sum != r.remains or not(ready)))) all {
        orders' = orders, overOrdered' = overOrdered, early' = early,
      } else {
        nondet i = Set(free.fold(9, (m, x) => if (x < m) x else m)).oneOf()
        all {
          orders' = orders.set(i, { amount: sum, bank: "queued", known: "waiting" }),
          overOrdered' = (overOrdered or sumOf(o => o.bank == "queued" or o.bank == "out") + sum - returned > due),
          early' = (early or undecided),
        }
      },
    }
  }

  action setOrder(i: int, o: Order): bool = all {
    orders' = orders.set(i, o), returned' = returned, overOrdered' = overOrdered, early' = early,
    keepFacts, keepTime, approved' = approved, readings' = readings,
  }
  // 銀行の側で進むこと。
  action bankMoves(i: int): bool = {
    val o = orders.get(i)
    any {
      all { o.bank == "queued", setOrder(i, { ...o, bank: "out" }) },
      all { o.bank == "queued", setOrder(i, { ...o, bank: "dead" }) },
      all { o.bank == "out", o.known == "sent", setOrder(i, { ...o, bank: "back" }) },
    }
  }
  // 槙野が結果を確かめる。onlyDead が偽なら、まだ出ていないだけの振込も「出なかった」とする。
  action learn(i: int, onlyDead: bool): bool = {
    val o = orders.get(i)
    any {
      all { o.known == "waiting", o.bank == "out", setOrder(i, { ...o, known: "sent" }) },
      all { o.known == "waiting", o.bank == "dead" or (not(onlyDead) and o.bank == "queued"), setOrder(i, { ...o, known: "failed" }) },
      all { o.known == "failed", o.bank == "out", setOrder(i, { ...o, known: "sent" }) },
      all { o.known == "sent", o.bank == "back", setOrder(i, { ...o, known: "back" }) },
    }
  }
  // 相良からの入金は、起きた事実なので、答えが決まる前でも、返しすぎより多くても、受け取る。
  action returns(n: int): bool = all {
    returned + n <= 3, sumOf(o => o.bank == "out") > returned,
    returned' = returned + n, orders' = orders, overOrdered' = overOrdered, early' = early,
    keepFacts, keepTime, approved' = approved, readings' = readings,
  }
  // 槙野が、答えを待たずに、銀行で申し出どおりの金額を振り込んだ。振り込んだ事実は、そのまま残す。
  action paysWithoutWaiting = all {
    undecided, paidKnown == 0, not(waiting), free != Set(),
    nondet i = Set(free.fold(9, (m, x) => if (x < m) x else m)).oneOf()
    setOrder(i, { amount: share, bank: "out", known: "sent" }),
  }
  action stutter = all { keepFacts, keepTime, keepMoney, approved' = approved, readings' = readings }

  action happens = any {
    { nondet p = Set("own", "business", "unknown").oneOf() answer(p) },
    correct, decideNeeded, paysWithoutWaiting, approve, stutter,
    { nondet n = Set(1, 2).oneOf() returns(n) },
    { nondet i = SLOTS.oneOf() bankMoves(i) },
  }
  action step = stepNotYetOut
  action deadline = thirtyDaysPass
  action learns = { nondet i = SLOTS.oneOf() learn(i, true) }
  // 案1：口座からまだ出ていないだけの振込を、「出なかった」とする。
  action stepNotYetOut = any { happens, deadline, { nondet i = SLOTS.oneOf() learn(i, false) },
    { nondet h = HANDS.oneOf() any { readOrder(h, false, true), commitOrder(h, true, true, true) } } }
  // 案2：結果を待つ振込が無いことを、確定の時点で確かめ直さない。
  action stepWaitingAsRead = any { happens, deadline, learns,
    { nondet h = HANDS.oneOf() any { readOrder(h, false, true), commitOrder(h, false, true, true) } } }
  // 案3：払い元と返す残りを、確定の時点で確かめ直さない。
  action stepFactsAsRead = any { happens, deadline, learns,
    { nondet h = HANDS.oneOf() any { readOrder(h, false, true), commitOrder(h, true, false, true) } } }
  // 案4：払い元が未定でも、相良の申し出だけで手配する。
  action stepOrderUndecided = any { happens, deadline, learns,
    { nondet h = HANDS.oneOf() any { readOrder(h, false, false), commitOrder(h, true, true, false) } } }
  // 案5：30日の期限を置かず、答えを待ち続ける。
  action stepWaitForever = any { happens, learns,
    { nondet h = HANDS.oneOf() any { readOrder(h, false, true), commitOrder(h, true, true, true) } } }
  // 案6：決まらない間の返すべき金額を、0円とみなす。操作は、決まりどおりの形と同じである。
  action stepUndecidedIsZero = any { happens, deadline, learns,
    { nondet h = HANDS.oneOf() any { readOrder(h, false, true), commitOrder(h, true, true, true) } } }
  // 案7：返すべき金額が0円なら、終わりとする。
  action stepZeroIsClosed = any { happens, deadline, learns,
    { nondet h = HANDS.oneOf() any { readOrder(h, true, true), commitOrder(h, true, true, true) } } }

  // 案8：30日たっても、槙野が認めるのを待つ。
  action stepWaitForApproval = any { happens, learns,
    all { not(thirty), thirty' = true, aged' = true, keepFacts, keepMoney, approved' = approved, readings' = readings },
    { nondet h = HANDS.oneOf() any { readOrder(h, false, true), commitOrder(h, true, true, true) } } }
  // 案9：仕事に必要かを決めていなくても、30日たてば認めたことにする。
  action stepApproveUnneeded = any { happens, learns,
    all { not(thirty), thirty' = true, aged' = true, keepFacts, keepMoney, approved' = share, readings' = readings },
    { nondet h = HANDS.oneOf() any { readOrder(h, false, true), commitOrder(h, true, true, true) } } }

  val oneWaiting = SLOTS.filter(i => orders.get(i).known == "waiting").size() <= 1
  val neverOverpayByOrder = not(overOrdered)
  val neverOrderEarly = not(early)
  val neverAskUndecided = undecided implies remains == 0
  val approvedAfterThirty = (aged and not(undecided) and due > 0) implies approved == due
  val neverApproveUnneeded = not(needed) implies approved == 0
  val booksMatchBank = SLOTS.forall(i => {
    val o = orders.get(i)
    and { o.known == "failed" implies o.bank == "dead", o.known == "sent" implies o.bank == "out" or o.bank == "back", o.known == "back" implies o.bank == "back" }
  })
  val neverAskUndecidedZero = undecided implies 0 - paidKnown >= 0
  val owed = if (payer == "business") 0 - paidKnown > 0 else share - paidKnown > 0
  // 返す残りがある時に、次に進められること。案5では30日の期限が来ず、案7では0円の立替に手配できない。
  val canWaitForDeadline = undecided
  val general = waiting or (not(undecided) and due > 0 and approved != due)
  val someoneCanActNoDeadline = (owed and free != Set()) implies (general or (ready and remains > 0))
  val someoneCanActZeroClosed = (owed and free != Set()) implies (general or canWaitForDeadline or (ready and remains > 0 and due > 0))
}
