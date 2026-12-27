// 二つの求めに一枚の領収書を出す間に、片方だけが変わっても、もう一方だけを確定しないか。
// 性質と、もとになる決まり：
//   bothOrNeither     RULE-21。選んだ求めは、すべて終わるか、一つも終わらない
//   sumIsReceipt      RULE-21。分けた額の合計は、領収書の額と同じである
//   splitsAsSeen      RULE-21。分け方は、書いている間に支払いが変わっていない時だけ当てる
//
// 本の求め1と、図録の求め2がある。領収書は3で、相良が1と2か、2と1に分ける。認める額は1か2。
// 相良は、槙野の画面を知らずに出す。どの操作も、読む一歩と確定する一歩に分けた。確定する前に、何度でも止まりうる。
// 槙野の答えは、見た内容の番号と比べて受ける（比べない形は検証4で調べる）。
// 捨てたもの：振込と返しすぎ（検証4で調べる）、求めていない買い物、合わせてまとまった支払い（業務の側の検証で調べる）。
//
//   quint verify "一枚の領収書と二つの求めの確定.qnt" --backend=tlc --invariants bothOrNeither sumIsReceipt splitsAsSeen → 違反なし
//   quint test "一枚の領収書と二つの求めの確定.qnt" → 重なりが起きる例
module receipt_for_two {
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

  action step = stepBy(ALL)
  val bothOrNeither = not(give.on) implies (reqs.get(1).split == reqs.get(2).split)
  val sumIsReceipt = (receipt and not(give.on)) implies reqs.get(1).yen + reqs.get(2).yen == 3
  val splitsAsSeen = not(staleSplit)

  // 書いている間に、図録の認める額が変わる。どちらも変えずに拒む。
  run changedWhileWritingTest = init.then(write(2)).then(look(2)).then(answer(2, 1)).then(commit(ALL)).expect(reqs.get(1).state == "waiting" and not(receipt))
  // 二つとも認めた後に、分けて出す。
  run splitTest = init.then(look(1)).then(answer(1, 2)).then(look(2)).then(answer(2, 1)).then(write(2)).then(commit(ALL)).expect(reqs.get(1).yen == 2 and reqs.get(2).yen == 1)
  // 領収書が先に確定する。槙野の答えを拒む。
  run receiptFirstTest = init.then(look(1)).then(write(1)).then(commit(ALL)).then(answer(1, 2)).expect(reqs.get(1).state == "receipt" and reqs.get(1).yen == 1)
}
