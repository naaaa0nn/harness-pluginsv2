// 支払いが分かれ、まとまる間に返金が届いても、返金が行き場を失わず、払った金額を超えないか。
module refund_move {
  type Rule = { movesFresh: bool, capsFresh: bool, together: bool, sumsUp: bool, settledFirst: bool }
  // どの決まりを当てるか。
  //   movesFresh    確定する時点の返金を、生まれた支払いに移す
  //   capsFresh     返金の残りを、確定する時点の値で確かめる
  //   together      無くなる支払いと、生まれる支払いを、一緒に確定する
  //   sumsUp        選んだ明細の合計が領収書の金額と同じ時だけ、領収書を分ける
  //   settledFirst  立替の精算が先に決めた入金を、返金にしない
  pure val ALL: Rule = { movesFresh: true, capsFresh: true, together: true, sumsUp: true, settledFirst: true }

  // 1 と 2 は同じ買い物の二枚の領収書の支払い、3 は二つがまとまった支払い、4 と 5 は 3 が分かれた支払い
  pure val PAYMENTS: Set[int] = 1.to(5)
  // 金額は、割合だけを保った小さな数にする。
  pure def amount(p: int): int = if (p == 4) 2 else if (p == 5) 1 else 3
  // 返金 1 と 2 は店からの返金、3 は、返金かもしれない口座の入金
  pure val REFUNDS: Set[int] = 1.to(3)
  type Refund = { of: int, amount: int }
  type Seen = { alive: Set[int], refunds: int -> Refund, deposit: str }
  type Job = { step: str, seen: Seen }

  var alive: Set[int]
  var refunds: int -> Refund      // of が 0 の返金は、まだ結び付いていない
  var deposit: str                // 口座の入金の行き先
  var half: bool                  // 生まれた支払いだけが確定し、元の支払いが残っているか
  var jobs: int -> Job            // 1 まとめる、2 分ける、3 から 5 は返金 1 から 3 を結び付ける、6 は立替の精算の答え

  pure def total(rs: int -> Refund, p: int): int = REFUNDS.filter(r => rs.get(r).of == p).fold(0, (a, r) => a + rs.get(r).amount)
  pure def move(rs: int -> Refund, from: Set[int], dest: int): int -> Refund =
    REFUNDS.mapBy(r => if (from.contains(rs.get(r).of)) { ...rs.get(r), of: dest } else rs.get(r))
  val now: Seen = { alive: alive, refunds: refunds, deposit: deposit }

  action init = {
    nondet a = Set(1, 3).oneOf()
    nondet b = Set(1, 3).oneOf()
    val rs = REFUNDS.mapBy(r => { of: 0, amount: if (r == 1) a else if (r == 2) b else 1 })
    begin(rs)
  }
  action begin(rs: int -> Refund): bool = all {
    alive' = Set(1, 2), refunds' = rs, deposit' = "確認待ち", half' = false,
    jobs' = 1.to(6).mapBy(j => { step: "まだ", seen: { alive: Set(1, 2), refunds: rs, deposit: "確認待ち" } }),
  }
  action read(j: int): bool = all {
    jobs.get(j).step == "まだ", jobs' = jobs.put(j, { step: "読んだ", seen: now }),
    alive' = alive, refunds' = refunds, deposit' = deposit, half' = half,
  }
  action finish(j: int): bool = all { jobs.get(j).step == "読んだ", jobs' = jobs.setBy(j, o => { ...o, step: "済み" }) }
  // 槙野が、二件は同じ支払いだと答える。
  action merge(r: Rule): bool = {
    val old = jobs.get(1).seen
    val ok = Set(1, 2).subseteq(alive) and total(refunds, 1) + total(refunds, 2) <= amount(3)
    val from = Set(1, 2)
    val moved = if (r.movesFresh) move(refunds, from, 3)
      else REFUNDS.mapBy(x => if (from.contains(old.refunds.get(x).of)) { ...refunds.get(x), of: 3 } else refunds.get(x))
    all {
      finish(1), deposit' = deposit,
      if (ok) all { alive' = if (r.together) alive.exclude(from).union(Set(3)) else alive.union(Set(3)), refunds' = moved, half' = not(r.together) }
      else all { alive' = alive, refunds' = refunds, half' = half },
    }
  }
  // 槙野が、領収書を明細ごとの支払いに分ける。second が偽なら、もう一件の明細がまだ届いていない。
  action split(r: Rule, second: bool): bool = {
    val old = jobs.get(2).seen
    val same = REFUNDS.filter(x => refunds.get(x).of == 3) == REFUNDS.filter(x => old.refunds.get(x).of == 3)
    val sum = if (second) amount(4) + amount(5) else amount(4)
    val ok = alive.contains(3) and same and total(refunds, 3) <= amount(4) and (not(r.sumsUp) or sum == amount(3))
    all {
      finish(2), deposit' = deposit, half' = half,
      if (ok) all { alive' = alive.exclude(Set(3)).union(if (second) Set(4, 5) else Set(4)), refunds' = move(refunds, Set(3), 4) }
      else all { alive' = alive, refunds' = refunds },
    }
  }
  // 返金を、いまある支払いに結び付ける。
  action attach(r: Rule, j: int, p: int): bool = {
    val x = j - 2
    val old = jobs.get(j).seen
    val used = if (r.capsFresh) total(refunds, p) else total(old.refunds, p)
    val free = if (x < 3) true else if (r.settledFirst) deposit == "確認待ち" else old.deposit == "確認待ち"
    val ok = alive.contains(p) and refunds.get(x).of == 0 and free and used + refunds.get(x).amount <= amount(p)
    all {
      j >= 3, j <= 5, finish(j), alive' = alive, half' = half, deposit' = deposit,
      refunds' = if (ok) refunds.setBy(x, o => { ...o, of: p }) else refunds,
    }
  }
  // 槙野が、店の明細を見て、まとめて戻った返金 1 と 2 を、二件の支払いに割り当てる。どう割り当ててもよい。
  action attachBoth(r: Rule, p: int, q: int): bool = {
    val old = jobs.get(3).seen
    val rs = if (r.capsFresh) refunds else old.refunds
    val moved = rs.setBy(1, o => { ...o, of: p }).setBy(2, o => { ...o, of: q })
    val ok = Set(p, q).subseteq(alive) and refunds.get(1).of == 0 and refunds.get(2).of == 0
      and Set(p, q).forall(x => total(moved, x) <= amount(x))
    all {
      jobs.get(3).step == "読んだ", jobs.get(4).step == "読んだ",
      jobs' = jobs.setBy(3, o => { ...o, step: "済み" }).setBy(4, o => { ...o, step: "済み" }),
      alive' = alive, half' = half, deposit' = deposit,
      refunds' = if (ok) refunds.setBy(1, o => { ...o, of: p }).setBy(2, o => { ...o, of: q }) else refunds,
    }
  }
  // 立替の精算が、入金は相良から戻ったお金だと知らせる。先に返金にしていれば、返金から外す。
  action reimbursed: bool = all {
    finish(6), deposit' = "経費の支払いではない", refunds' = refunds.setBy(3, o => { ...o, of: 0 }), alive' = alive, half' = half,
  }
  action stutter = all { alive' = alive, refunds' = refunds, deposit' = deposit, half' = half, jobs' = jobs }
  action stepBy(r: Rule): bool = any {
    { nondet j = 1.to(6).oneOf() read(j) },
    merge(r),
    { nondet second = Set(true, false).oneOf() split(r, second) },
    { nondet j = 3.to(5).oneOf() nondet p = PAYMENTS.oneOf() attach(r, j, p) },
    { nondet p = PAYMENTS.oneOf() nondet q = PAYMENTS.oneOf() attachBoth(r, p, q) },
    reimbursed, stutter,
  }
  action step = stepBy(ALL)

  // 支払いごとの返金の合計は、支払いの金額を超えない。
  val refundsWithin = alive.forall(p => total(refunds, p) <= amount(p))
  // 返金の元の支払いは、いまある支払いである。
  val refundsFollow = REFUNDS.forall(r => refunds.get(r).of == 0 or alive.contains(refunds.get(r).of))
  // 元の支払いと、生まれた支払いが、同時に残らない。
  val oneSide = not(half) and not(alive.contains(3) and (alive.contains(1) or alive.contains(4)))
  // 領収書を分けても、金額の合計は変わらない。
  val sumKept = alive.contains(4) implies alive.fold(0, (a, p) => a + amount(p)) == amount(3)
  // 立替の精算が決めた入金は、返金に数えない。
  val notRefund = deposit == "経費の支払いではない" implies refunds.get(3).of == 0

  // まとめている間に返金が結び付いても、生まれた支払いに移る。
  run moveTest = begin(REFUNDS.mapBy(r => { of: 0, amount: 1 })).then(read(1)).then(read(3)).then(attach(ALL, 3, 1)).then(merge(ALL))
    .expect(alive == Set(3) and refunds.get(1).of == 3)
  // まとまった支払いを、もう一度分ける。
  run splitTest = begin(REFUNDS.mapBy(r => { of: 0, amount: 1 })).then(read(1)).then(merge(ALL)).then(read(2)).then(split(ALL, true)).expect(alive == Set(4, 5))
  // 明細が一件しか届いていなければ、分けられない。
  run tooEarlyTest = begin(REFUNDS.mapBy(r => { of: 0, amount: 1 })).then(read(1)).then(merge(ALL)).then(read(2)).then(split(ALL, false)).expect(alive == Set(3))
  // 全額の返金が二度重なる。
  run capTest = begin(REFUNDS.mapBy(r => { of: 0, amount: 3 })).then(read(3)).then(read(4)).then(attach(ALL, 3, 1)).then(attach(ALL, 4, 1)).expect(refunds.get(2).of == 0)
  // まとめて戻った返金を、二件の支払いに割り当てる。
  run bundledTest = begin(REFUNDS.mapBy(r => { of: 0, amount: 3 })).then(read(3)).then(read(4)).then(attachBoth(ALL, 1, 2))
    .expect(refunds.get(1).of == 1 and refunds.get(2).of == 2)
  // 立替の精算の答えが、槙野の答えより先に確定する。
  run depositTest = begin(REFUNDS.mapBy(r => { of: 0, amount: 1 })).then(read(5)).then(read(6)).then(reimbursed).then(attach(ALL, 5, 1)).expect(refunds.get(3).of == 0)
}
