// 二つの求めに一枚の領収書を出す間に、片方だけが変わっても、もう一方だけを確定しないか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「一枚の領収書と二つの求めの確定.qnt」にある。
//
//   quint verify "一枚の領収書と二つの求めの確定_直す前.qnt" --backend=tlc --step=stepRereadsOne --invariants splitsAsSeen
//     → 違反。相良が書いている間に、図録の認める額が変わった。本だけを読み直し、見ていない図録の支払いに、分けた額を当てた。
//   quint verify "一枚の領収書と二つの求めの確定_直す前.qnt" --backend=tlc --step=stepOneByOne --invariants bothOrNeither
//     → 違反。本だけを領収書の額にして止まり、図録は認めた額のまま残った。合わせると、領収書より多い。
module receipt_for_two_before {
  // どの仕組みを当てるか。
  //   rereadsAll   選んだ求めのすべてを、ロックの後に読み直す。偽なら、初めの一つだけを読み直す
  //   together     二つの求めと支払いを、一つのトランザクションで確定する
  type Design = { rereadsAll: bool, together: bool }
  pure val ALL: Design = { rereadsAll: true, together: true }
  pure val REQUESTS: Set[int] = Set(1, 2)
  // rev は、内容の番号。yen は支払いの金額で、0 は支払いが無い
  type Req = { state: str, rev: int, yen: int, split: bool }
  type Give = { on: bool, chosen: Set[int], first: int, revs: int -> int, done: Set[int] }
  type Look = { on: bool, rev: int }
  pure val NO_GIVE: Give = { on: false, chosen: Set(), first: 0, revs: Map(1 -> 0, 2 -> 0), done: Set() }
  var reqs: int -> Req
  var give: Give
  var owner: int -> Look
  var receipt: bool            // 領収書を受けた
  var staleSplit: bool         // 見ていない支払いに、分けた額を当てた（検査のためだけに持つ）

  action init = all {
    reqs' = REQUESTS.mapBy(_ => { state: "waiting", rev: 0, yen: 0, split: false }), give' = NO_GIVE, owner' = REQUESTS.mapBy(_ => { on: false, rev: 0 }),
    receipt' = false, staleSplit' = false,
  }
  action look(i: int): bool = all {
    not(owner.get(i).on), reqs.get(i).rev < 3, owner' = owner.set(i, { on: true, rev: reqs.get(i).rev }), reqs' = reqs, give' = give, receipt' = receipt, staleSplit' = staleSplit,
  }
  // a が 0 なら、認めないと決める。
  action answer(i: int, a: int): bool = {
    val q = reqs.get(i)
    val stale = owner.get(i).rev != q.rev
    val ok = q.state != "receipt" and not(stale) and q.state != (if (a > 0) "accepted" else "declined")
    all {
      owner.get(i).on, owner' = owner.set(i, { on: false, rev: 0 }),
      reqs' = if (ok) reqs.set(i, { state: if (a > 0) "accepted" else "declined", rev: q.rev + 1, yen: a, split: false }) else reqs,
      give' = give, receipt' = receipt, staleSplit' = staleSplit,
    }
  }
  // 相良が、二つの支払いを見て、領収書を分ける。
  action write(first: int): bool = all {
    not(give.on), not(receipt), give' = { on: true, chosen: REQUESTS, first: first, revs: REQUESTS.mapBy(i => reqs.get(i).rev), done: Set() },
    reqs' = reqs, owner' = owner, receipt' = receipt, staleSplit' = staleSplit,
  }
  pure def share(g: Give, i: int): int = if (i == 1) g.first else 3 - g.first
  // 確定する。一つに確定しない形なら、一件ずつ進み、間で止まりうる。
  action commit(d: Design): bool = {
    val check = if (d.rereadsAll) give.chosen else Set(1)
    val ok = check.forall(i => reqs.get(i).rev == give.revs.get(i)) or give.done != Set()
    val left = give.chosen.exclude(give.done)
    all {
      give.on, owner' = owner,
      nondet now = (if (d.together) Set(left) else left.map(i => Set(i))).oneOf()
      all {
        reqs' = if (ok) REQUESTS.mapBy(i => if (now.contains(i)) { state: "receipt", rev: reqs.get(i).rev + 1, yen: share(give, i), split: true } else reqs.get(i)) else reqs,
        staleSplit' = (staleSplit or (ok and now.exists(i => reqs.get(i).rev != give.revs.get(i)))),
        receipt' = (receipt or ok),
        give' = if (ok and give.done.union(now) != give.chosen) { ...give, done: give.done.union(now) } else NO_GIVE,
      },
    }
  }
  action stop = all { give.on, give' = NO_GIVE, reqs' = reqs, owner' = owner, receipt' = receipt, staleSplit' = staleSplit }
  action stutter = all { reqs' = reqs, give' = give, owner' = owner, receipt' = receipt, staleSplit' = staleSplit }
  action stepBy(d: Design): bool = {
    nondet i = REQUESTS.oneOf()
    any {
      look(i), { nondet a = Set(0, 1, 2).oneOf() answer(i, a) }, { nondet n = Set(1, 2).oneOf() write(n) }, commit(d), stop, stutter,
    }
  }

  // 選んだ求めのうち、初めの一つだけを読み直す。
  action stepRereadsOne = stepBy({ ...ALL, rereadsAll: false })
  // 二つの求めを、一つずつ確定する。
  action stepOneByOne = stepBy({ ...ALL, together: false })
  action step = stepRereadsOne
  val bothOrNeither = not(give.on) implies (reqs.get(1).split == reqs.get(2).split)
  val sumIsReceipt = (receipt and not(give.on)) implies reqs.get(1).yen + reqs.get(2).yen == 3
  val splitsAsSeen = not(staleSplit)
}
