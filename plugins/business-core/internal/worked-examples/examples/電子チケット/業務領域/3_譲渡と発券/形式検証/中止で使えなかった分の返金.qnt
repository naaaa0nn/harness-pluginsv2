// 中止で一部だけを使えなくなった券の返金を、代表がどう決めても、二度返さず、上限を超えず、決めないまま終わらないか。
// 確かめる決まりと、性質の名前：
//   中止で使えなかった分を返すか決める（業務知識）     paidAsDecided、toldIsDecided、neverEndsUndecided、amountByPerson、neverLowered
//   中止になった時に返す額（業務知識）                 neverOverPrice、fullTopsUp
//   BDD-TICKET-ISSUING-044（永続化。申し立てと重なる）  neverOverPrice、toldIsDecided
//
// 額が妥当かは調べない。代表が、一件ごとの事情を見て決めるからである。代表は、上限の内のどの額にも決めうるものとした。
// どの処理も、読む一歩と確定する一歩に分けた。間に、まとめて決めること、個別に直すこと、申し立てに払うこと、ほかの日の中止が確定できる。
// 捨てたもの：中止を決めること、その日を締めること、取り上げ、だれを同じ事情とみるか。券は二枚、最初の値段は3、払った額は2か3である。
//
//   quint verify "中止で使えなかった分の返金.qnt" --backend=tlc --invariants paidAsDecided neverOverPrice neverLowered toldIsDecided neverEndsUndecided fullTopsUp amountByPerson
//   quint verify "中止で使えなかった分の返金.qnt" --backend=tlc --temporal everyTicketDecided
//   quint test "中止で使えなかった分の返金.qnt"
module partial_refund {
  type Work = { op: str, tickets: Set[int], amount: int }   // op は "none"、"batch"（まとめて決める）、"fix"（個別に直す）、"claim"（入れなかった申し立てに払う）、"full"（全額を返す）
  pure val TICKETS: Set[int] = Set(1, 2)
  pure val SLOTS: Set[int] = Set(1, 2)
  pure val PRICE: int = 3                       // 最初に売れた時の値段
  pure val AMOUNTS: Set[int] = 0.to(PRICE)      // 代表が決めうる額。0円は、返さないと決めたことである
  pure val IDLE: Work = { op: "none", tickets: Set(), amount: 0 }
  pure val WORKS: Set[Work] = Set(
    tuples(TICKETS.powerset().exclude(Set(Set())), AMOUNTS).map(((ts, n)) => { op: "batch", tickets: ts, amount: n }),
    tuples(TICKETS, Set(1, 2, 3)).map(((t, n)) => { op: "fix", tickets: Set(t), amount: n }),
    tuples(TICKETS, Set(1, 3)).map(((t, n)) => { op: "claim", tickets: Set(t), amount: n }),
    TICKETS.map(t => { op: "full", tickets: Set(t), amount: 0 })
  ).flatten()

  var paid: int                  // 代金を払った人が払った額
  var same: bool                 // 代金を払った人と、いまの持ち主が同じ
  var allLost: Set[int]          // ほかの日も中止になり、一度も使われず、どの権利も使えなくなった券
  var decided: int -> int        // 一部の返金として決めた額。-1 は、まだ決めていない
  var partial: int -> int        // 一部の返金として渡した額の合計
  var claimed: int -> int        // 申し立てに払った額。-1 は、払っていない
  var full: int -> int           // 全額の返金として返した額。-1 は、まだ返していない
  var told: Set[int]             // 額が決まったと知らせた券
  var finished: bool             // この中止の返金を終えた
  var works: int -> Work         // 読んで、まだ確定していない処理
  var lowered: bool              // 決めた額が下がった（検査のためだけに持つ）
  var byRule: bool               // 額が、人が決めずに決まった（検査のためだけに持つ）

  action init = { nondet p = Set(2, PRICE).oneOf() nondet s = Set(true, false).oneOf() initWith(p, s) }
  action initWith(p: int, s: bool): bool = all {
    paid' = p, same' = s, allLost' = Set(), decided' = TICKETS.mapBy(_ => -1), partial' = TICKETS.mapBy(_ => 0), claimed' = TICKETS.mapBy(_ => -1),
    full' = TICKETS.mapBy(_ => -1), told' = Set(), finished' = false, works' = SLOTS.mapBy(_ => IDLE), lowered' = false, byRule' = false,
  }
  action keepWorld = all { paid' = paid, same' = same }
  action keepMoney = all { decided' = decided, partial' = partial, claimed' = claimed, full' = full, told' = told, lowered' = lowered, byRule' = byRule }

  pure def plus(n: int): int = if (n < 0) 0 else n
  // 代金を払った人と、持ち主が、その券で受け取った合計。別の人なら、足さない。
  def gotPayer(t: int): int = partial.get(t) + plus(full.get(t)) + (if (same) plus(claimed.get(t)) else 0)
  def gotHolder(t: int): int = plus(claimed.get(t)) + (if (same) partial.get(t) + plus(full.get(t)) else 0)
  def open(t: int): bool = not(allLost.contains(t)) and full.get(t) == -1

  // その券について、いま確定してよいか。上限は、確定する時に、同じ人が受け取った額から見る。
  def fits(w: Work, t: int): bool =
    if (w.op == "batch") open(t) and decided.get(t) == -1 and gotPayer(t) + w.amount <= PRICE
    else if (w.op == "fix") open(t) and decided.get(t) >= 0 and w.amount > decided.get(t) and gotPayer(t) + w.amount - decided.get(t) <= PRICE
    else if (w.op == "claim") claimed.get(t) == -1 and gotHolder(t) + w.amount <= PRICE
    else allLost.contains(t) and full.get(t) == -1

  action read(s: int, w: Work): bool = all {
    works.get(s) == IDLE, not(finished), w.tickets.forall(t => fits(w, t)), works' = works.set(s, w), allLost' = allLost, finished' = finished, keepWorld, keepMoney,
  }
  // まとめて決めた時は、確定できる券だけを確定し、残りは「まだ決めていない」のまま残す。
  action commit(s: int): bool = {
    val w = works.get(s)
    val ok = w.tickets.filter(t => fits(w, t))
    all {
      w != IDLE, works' = works.set(s, IDLE), allLost' = allLost, finished' = finished, keepWorld,
      decided' = decided.keys().mapBy(t => if (ok.contains(t) and (w.op == "batch" or w.op == "fix")) w.amount else decided.get(t)),
      partial' = partial.keys().mapBy(t => if (not(ok.contains(t))) partial.get(t) else if (w.op == "batch") partial.get(t) + w.amount
        else if (w.op == "fix") partial.get(t) + w.amount - decided.get(t) else partial.get(t)),
      claimed' = claimed.keys().mapBy(t => if (ok.contains(t) and w.op == "claim") w.amount else claimed.get(t)),
      full' = full.keys().mapBy(t => if (ok.contains(t) and w.op == "full") plus(paid - gotPayer(t)) else full.get(t)),
      told' = told.union(if (w.op == "claim") Set() else ok),
      lowered' = (lowered or ok.exists(t => decided.get(t) >= 0 and (w.op == "batch" or w.op == "fix") and w.amount < decided.get(t))), byRule' = byRule,
    }
  }
  action stop(s: int): bool = all { works.get(s) != IDLE, works' = works.set(s, IDLE), allLost' = allLost, finished' = finished, keepWorld, keepMoney }
  // ほかの日も中止になる。使われた券では起きない。
  action loseRest(t: int): bool = all { open(t), not(finished), allLost' = allLost.union(Set(t)), finished' = finished, works' = works, keepWorld, keepMoney }
  def left: Set[int] = TICKETS.filter(t => if (allLost.contains(t)) full.get(t) == -1 else decided.get(t) == -1)
  // 残りが無くなった時だけ、この中止の返金を終える。
  action finish = all { not(finished), left == Set(), finished' = true, allLost' = allLost, works' = works, keepWorld, keepMoney }
  // 代表が、残った券を一枚ずつ決める。額は、上限の内で何でもよい。
  action decideOne = all {
    not(finished), left != Set(), nondet t = left.oneOf()
    all {
      decided' = if (open(t)) decided.set(t, 0) else decided, full' = if (open(t)) full else full.set(t, plus(paid - gotPayer(t))), told' = told.union(Set(t)),
      partial' = partial, claimed' = claimed, lowered' = lowered, byRule' = byRule, allLost' = allLost, finished' = finished, works' = works, keepWorld,
    }
  }
  action stutter = all { allLost' = allLost, finished' = finished, works' = works, keepWorld, keepMoney }
  action step = any {
    { nondet s = SLOTS.oneOf() nondet w = WORKS.oneOf() read(s, w) },
    { nondet s = SLOTS.oneOf() commit(s) },
    { nondet s = SLOTS.oneOf() stop(s) },
    { nondet t = TICKETS.oneOf() loseRest(t) },
    finish, decideOne, stutter,
  }

  // 渡した一部の返金の合計は、決めた額と同じである。二度渡すと、違ってくる。
  val paidAsDecided = TICKETS.forall(t => partial.get(t) == plus(decided.get(t)))
  // 同じ人が、一枚の券で受け取る合計は、最初の値段を超えない。
  val neverOverPrice = TICKETS.forall(t => gotPayer(t) <= PRICE and gotHolder(t) <= PRICE)
  val neverLowered = not(lowered)
  // 額が決まったと知らせた券は、本当に決まっている。
  val toldIsDecided = told.forall(t => decided.get(t) >= 0 or full.get(t) >= 0)
  // 決めていない券を残したまま、終わらせない。
  val neverEndsUndecided = finished implies left == Set()
  // どの権利も使えなくなって全額を返す時は、先に返した一部と合わせて、払った額になる。その人が受け取る合計は、払った額より少なくならない。
  val fullTopsUp = TICKETS.forall(t => and { full.get(t) > 0 implies partial.get(t) + full.get(t) <= paid, full.get(t) >= 0 implies gotPayer(t) >= paid })
  val amountByPerson = not(byRule)
  // 代表が、残った券をいつか決めるなら、どの券も決まる。
  temporal everyTicketDecided = weakFair(decideOne, (decided, full)) implies eventually(always(left == Set()))
  temporal decidedWithoutDeciding = eventually(always(left == Set()))

  // 前件に届く例
  action does(s: int, o: str, ts: Set[int], n: int): bool = read(s, { op: o, tickets: ts, amount: n })
  // BDD-TICKET-ISSUING-042：二枚をまとめて決め、終える。
  run batchTest = initWith(3, true).then(does(1, "batch", Set(1, 2), 1)).then(commit(1)).expect(partial == Map(1 -> 1, 2 -> 1)).then(finish)
  // BDD-TICKET-ISSUING-043：まとめて決めた後に、一枚だけ額を増やす。差だけを渡す。
  run fixTest = initWith(3, true).then(does(1, "batch", Set(1, 2), 1)).then(commit(1)).then(does(1, "fix", Set(2), 2)).then(commit(1)).expect(partial == Map(1 -> 1, 2 -> 2))
  // BDD-TICKET-ISSUING-044：まとめて決める途中で、申し立てに全額が払われる。上限を超える一枚は決まらず、残りに残る。
  run claimMeanwhileTest =
    initWith(3, true).then(does(1, "batch", Set(1, 2), 1)).then(does(2, "claim", Set(1), 3)).then(commit(2)).then(commit(1))
      .expect(partial == Map(1 -> 0, 2 -> 1) and left == Set(1) and told == Set(2))
  // 払った人と持ち主が別の人なら、申し立てに払っても、払った人への返金は変わらない。
  run differentPeopleTest = initWith(3, false).then(does(1, "claim", Set(1), 3)).then(commit(1)).then(does(1, "batch", Set(1), 3)).then(commit(1)).expect(partial.get(1) == 3 and gotPayer(1) == 3)
  // 二つの決定が重なる。先に確定した額が残る。
  run twoBatchesTest = initWith(3, true).then(does(1, "batch", Set(1, 2), 2)).then(does(2, "batch", Set(1), 1)).then(commit(2)).then(commit(1)).expect(partial == Map(1 -> 1, 2 -> 2))
  // 一部を返した後に、ほかの日も中止になる。残りだけを返す。
  run restLostTest = initWith(3, true).then(does(1, "batch", Set(1), 1)).then(commit(1)).then(loseRest(1)).then(does(1, "full", Set(1), 0)).then(commit(1)).expect(full.get(1) == 2 and gotPayer(1) == 3)
  // 決めていない券が残る間は、終えられない。
  run notFinishedTest = initWith(3, true).then(does(1, "batch", Set(1), 0)).then(commit(1)).then(finish).fail()
}
