// 一つの立替について、振込の結果が分からない間にも、払い元の答えが変わっても、返しすぎる振込を手配しないか（直した後）。
// 確かめる決まりと、性質の名前：
//   従業員の立替の業務知識 状態不変条件1「一つの立替に、結果を待っている振込は一件以下である」   oneWaiting
//   従業員の立替の業務知識「振込を手配する」、立替の精算の永続化 BDD-ADVANCE-SETTLEMENT-025、026   neverOverpayByOrder
//   立替の払い元の業務連携「返してよいのは、明細を確かめて、相良のお金だと決まってから」             neverOrderEarly
//   立替の払い元の業務連携「返した後に、また払い元が未定に戻った場合」、従業員の立替の業務知識「返しすぎた金額」  neverAskUndecided
//   従業員の立替の業務知識「振込の結果を確かめる」                                                 booksMatchBank
//   従業員の立替の業務知識「立替の状態」、「将来の義務」                                           someoneCanAct
//   従業員の立替の業務知識「30日たったら、認めたことにする」                                       approvedAfterThirty
//
// 振込を手配する処理は、立替の事実を読む一歩と、確定する一歩に分けた。間に、別の手配も、払い元の答えも確定できる。
// 銀行の側で振込がどうなったか（bank）と、槙野が確かめた結果（known）を、別の状態にした。二つは遅れて一致する。
//
//   neverOverpayByOrder   手配した時に、銀行の側でこれから出るもの、出たものを合わせても、返すべき金額を超えない
//   neverOrderEarly       「相良のお金」で仕事に必要だと決まるか、30日たつまで、手配しない
//   neverAskUndecided     返すべき金額が決まらない間は、振り込んだ金額があっても、返しすぎと示さない
//   booksMatchBank        結果を確かめた振込は、銀行の側の事実と同じである
//   someoneCanAct         返す残りがあるなら、時がたつか、誰かが行える次の操作がある
//   approvedAfterThirty   申請から30日たった後に返すべき金額が決まっていれば、その金額を認めてある
//
// 明細が届いたかは、「支払いの確認」が答えに含めるので、ここでは別に見ない。30日は、返す前なら申請から、返した後なら
// 決まらない状態に戻った時から数える。槙野が、待たずに銀行で振り込むことも、起こるとした。
//
// 捨てたもの：人の名、日付、返しすぎを伝えること、槙野が引き受けること（「引き受けた後の入金.qnt」で調べる）、ほかの立替。
// 金額は1か2とし、立替は一つ、振込は三回まで、払い元の答えが変わるのは三回まで、金額が変わるか、必要かが決まらない状態に戻るのは、合わせて一回までとした。
// 相良が振り込んで返す金額は、返しすぎた金額より多いことも、払い元の答えより先に届くこともある。
//
//   quint verify "振込の結果と払い元の答え.qnt" --backend=tlc --invariants oneWaiting neverOverpayByOrder neverOrderEarly neverAskUndecided booksMatchBank someoneCanAct approvedAfterThirty → 違反なし
//   quint test "振込の結果と払い元の答え.qnt" → 重なりが起きる例
module transfer_and_payer {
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
  var needed: str                // 仕事に必要かの、槙野の決定。open（まだ）| yes（必要）| no（必要でない）
  var thirty: bool               // 待つ30日がたった。返した後に決まらない状態へ戻ると、数え直す
  var aged: bool                 // 申請から30日たった。数え直さない
  var approved: int              // 認めた金額。0 は、まだ認めていない
  var orders: int -> Order
  var returned: int              // 相良から入った金額
  var readings: int -> Reading   // 読み終えて、まだ確定していない手配
  var answers: int               // 払い元の答えが変わった回数（探索の上限のためだけに持つ）
  var corrected: bool            // 金額が変わった（探索の上限のためだけに持つ）
  var overOrdered: bool          // 返しすぎる振込を手配した（検査のためだけに持つ）
  var early: bool                // 待つべきものを待たずに手配した（検査のためだけに持つ）

  // 払い元か、仕事に必要かが決まらないまま30日たっていなければ、返すべき金額は決まらない。事業のお金なら、必要かを待たない。
  pure def unsettled(p: str, n: str): bool = p == "unknown" or (p == "own" and n == "open")
  pure def openFor(p: str, n: str, th: bool): bool = unsettled(p, n) and not(th)
  pure def dueFor(p: str, s: int, n: str): int = if (p == "business" or n == "no") 0 else s
  val undecided = openFor(payer, needed, thirty)
  val due = dueFor(payer, share, needed)
  def sumOf(p: Order => bool): int = SLOTS.fold(0, (s, i) => if (p(orders.get(i))) s + orders.get(i).amount else s)
  val paidKnown = sumOf(o => o.known == "sent") - returned
  // 正なら返す残り、負なら返しすぎ。決まらない間は、どちらも無い。
  val remains = if (undecided) 0 else due - paidKnown
  val waiting = SLOTS.exists(i => orders.get(i).known == "waiting")
  // 返すべき金額が0円の立替に残りがあるのは、相良が多く戻した時だけである。その分は、認め直さなくても返せる。
  val ready = not(undecided) and (approved == due or due == 0)
  val free = SLOTS.filter(i => orders.get(i) == NONE)

  action init = { nondet s = Set(1, 2).oneOf() nondet n = Set("open", "yes", "no").oneOf() initWith(s, n) }
  action initWith(s: int, n: str): bool = all {
    payer' = "unknown", share' = s, needed' = n, thirty' = false, aged' = false, approved' = 0,
    orders' = SLOTS.mapBy(i => NONE), returned' = 0, readings' = HANDS.mapBy(h => IDLE),
    answers' = 0, corrected' = false, overOrdered' = false, early' = false,
  }
  action keepFacts = all { payer' = payer, share' = share, needed' = needed, answers' = answers, corrected' = corrected }
  action keepTime = all { thirty' = thirty, aged' = aged }
  action keepMoney = all { orders' = orders, returned' = returned, overOrdered' = overOrdered, early' = early }

  // 申請から30日たった後は、返すべき金額が決まるか変わるたびに、その金額を認めたことにする。
  def approvedWith(p: str, s: int, n: str, th: bool, ag: bool): int =
    if (ag and dueFor(p, s, n) > 0 and not(openFor(p, n, th))) s else approved
  // 相良の手元にお金がある間に、決まっていたことが決まらない状態へ戻れば、30日を数え直す。もう待っている間は、数え直さない。
  def thirtyAfter(p: str, n: str): bool =
    if (unsettled(p, n) and not(unsettled(payer, needed)) and paidKnown > 0) false else thirty
  action answer(p: str): bool = {
    val th = thirtyAfter(p, needed)
    all {
      p != payer, answers < 3, payer' = p, answers' = answers + 1, share' = share, needed' = needed, corrected' = corrected,
      thirty' = th, aged' = aged, keepMoney, approved' = approvedWith(p, share, needed, th, aged), readings' = readings,
    }
  }
  // 槙野が、仕事に必要かを決める。
  action decideNeeded(n: str): bool = all {
    needed == "open", n != "open", needed' = n, payer' = payer, share' = share, answers' = answers, corrected' = corrected,
    keepTime, keepMoney, approved' = approvedWith(payer, share, n, thirty, aged), readings' = readings,
  }
  // 支払いの金額が変わって、分け方を決め直すまで、仕事に必要かも決まらない状態へ戻る。
  action reopenNeeded = all {
    not(corrected), needed != "open", corrected' = true, needed' = "open", payer' = payer, share' = share, answers' = answers,
    thirty' = thirtyAfter(payer, "open"), aged' = aged, keepMoney,
    approved' = approvedWith(payer, share, "open", thirtyAfter(payer, "open"), aged), readings' = readings,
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
    correct, decideNeeded("yes"), decideNeeded("no"), reopenNeeded, paysWithoutWaiting, approve, stutter,
    { nondet n = Set(1, 2).oneOf() returns(n) },
    { nondet i = SLOTS.oneOf() bankMoves(i) },
  }
  action step = any {
    happens, thirtyDaysPass,
    { nondet i = SLOTS.oneOf() learn(i, true) },
    { nondet h = HANDS.oneOf() any { readOrder(h, false, true), commitOrder(h, true, true, true) } },
  }

  val oneWaiting = SLOTS.filter(i => orders.get(i).known == "waiting").size() <= 1
  val neverOverpayByOrder = not(overOrdered)
  val neverOrderEarly = not(early)
  val neverAskUndecided = undecided implies remains == 0
  val approvedAfterThirty = (aged and not(undecided) and due > 0) implies approved == due
  val booksMatchBank = SLOTS.forall(i => {
    val o = orders.get(i)
    and { o.known == "failed" implies o.bank == "dead", o.known == "sent" implies o.bank == "out" or o.bank == "back", o.known == "back" implies o.bank == "back" }
  })
  // 返す残りがある時に、次に進められること。順に、結果を待つ、認める、手配する、30日たつのを待つ。
  // 振込の枠を使い切った所は、探索の上限なので除く。
  val owed = due - paidKnown > 0
  val someoneCanAct = (owed and free != Set()) implies or {
    waiting, not(undecided) and due > 0 and approved != due, ready and remains > 0, undecided and not(thirty),
  }

  // 正常な流れ：相良のお金だと決まり、認めて、振込が口座から出る（6月18日の試し刷り）。
  run paidTest = initWith(1, "yes").then(answer("own")).then(approve)
    .then(readOrder(1, false, true)).then(commitOrder(1, true, true, true)).then(bankMovesTo(1, "out")).then(learn(1, true))
    .expect(remains == 0 and orders.get(1).known == "sent")
  // 二つの手配がどちらも読み終え、先の一件が確定した後に、もう一件が確定しようとする。
  run twoOrdersTest = initWith(1, "yes").then(answer("own")).then(approve)
    .then(readOrder(1, false, true)).then(readOrder(2, false, true)).then(commitOrder(1, true, true, true)).then(commitOrder(2, true, true, true))
    .expect(SLOTS.filter(i => orders.get(i).known == "waiting").size() == 1)
  // 手配を読んだ後に、事業のカードで払ったと決まる。何も手配しない。
  run answerInBetweenTest = initWith(1, "yes").then(answer("own")).then(approve)
    .then(readOrder(1, false, true)).then(answer("business")).then(commitOrder(1, true, true, true))
    .expect(not(waiting))
  // 振込先に入らず戻ってきたので、もう一度返す。
  run bouncedTest = initWith(1, "yes").then(answer("own")).then(approve)
    .then(readOrder(1, false, true)).then(commitOrder(1, true, true, true)).then(bankMovesTo(1, "out")).then(learn(1, true))
    .then(bankMovesTo(1, "back")).then(learn(1, true)).expect(remains == 1)
    .then(readOrder(1, false, true)).then(commitOrder(1, true, true, true)).then(bankMovesTo(2, "out")).then(learn(2, true))
    .expect(remains == 0)
  // 30日たっても決まらず、申し出どおりに返した後に、事業のカードで払ったと決まる。
  run declaredTest = initWith(1, "yes").then(thirtyDaysPass).expect(approved == 1)
    .then(readOrder(1, false, true)).then(commitOrder(1, true, true, true)).then(bankMovesTo(1, "out")).then(learn(1, true))
    .then(answer("business")).expect(remains == -1)
  // 相良が、返しすぎた1より多い2を振り込んだ。多い1を、槙野が返す。
  run returnedTooMuchTest = initWith(1, "yes").then(thirtyDaysPass).expect(approved == 1)
    .then(readOrder(1, false, true)).then(commitOrder(1, true, true, true)).then(bankMovesTo(1, "out")).then(learn(1, true))
    .then(answer("business")).then(returns(2)).expect(due == 0 and remains == 1)
    .then(readOrder(1, false, true)).then(commitOrder(1, true, true, true)).expect(waiting)
  // 待つべきものがある間は、手配を始められない。
  run mustWaitTest = initWith(1, "yes").then(readOrder(1, false, true)).fail()
  // 待たずに振り込んだ後に、未定が続いても、返しすぎとは示さない。事業のお金と決まると、返しすぎになる。
  run paidBeforeAnswerTest = initWith(1, "yes").then(paysWithoutWaiting).expect(remains == 0)
    .then(answer("business")).expect(remains == -1)
  // 返した後に払い元が未定へ戻る。30日を数え直し、たっても決まらなければ、返したままにする。
  run backToUnknownTest = initWith(1, "yes").then(thirtyDaysPass).expect(approved == 1)
    .then(readOrder(1, false, true)).then(commitOrder(1, true, true, true)).then(bankMovesTo(1, "out")).then(learn(1, true))
    .then(answer("own")).then(answer("unknown")).expect(undecided and remains == 0)
    .then(thirtyDaysPass).expect(not(undecided) and remains == 0)
  // 仕事に必要かを決めないまま30日たてば、認めたことにして返す。後で必要でないと決まれば、返しすぎになる。
  run unneededLaterTest = initWith(1, "open").then(answer("own")).expect(undecided).then(thirtyDaysPass).expect(approved == 1 and remains == 1)
    .then(readOrder(1, false, true)).then(commitOrder(1, true, true, true)).then(bankMovesTo(1, "out")).then(learn(1, true))
    .then(decideNeeded("no")).expect(remains == -1)
  // 返した後に、必要かが決まらない状態へ戻る。30日を数え直し、返しすぎとは示さない。
  run reopenedTest = initWith(1, "yes").then(answer("own")).then(approve)
    .then(readOrder(1, false, true)).then(commitOrder(1, true, true, true)).then(bankMovesTo(1, "out")).then(learn(1, true))
    .then(reopenNeeded).expect(undecided and remains == 0).then(thirtyDaysPass).expect(not(undecided) and remains == 0)
  // 30日たった後に、店の返金で金額が変わる。変わった金額を認めたことにする。
  run changedAfterThirtyTest = initWith(2, "yes").then(thirtyDaysPass).expect(approved == 2).then(correct).expect(approved == 1 and ready)
  action bankMovesTo(i: int, b: str): bool = setOrder(i, { ...orders.get(i), bank: b })
}
