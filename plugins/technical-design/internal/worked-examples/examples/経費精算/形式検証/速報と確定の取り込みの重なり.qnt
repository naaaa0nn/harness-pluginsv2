// 番号のある速報と確定が、領収書の記録と重なり、二度届き、途中で止まっても、二度の買い物が二件のままか。
// 性質と、もとになる決まり：
//   numbersApart    [支払いを一度だけ数える](../題材の説明.md#知らせと支払い)。番号の違う明細は、同じ支払いに結び付かない
//   sameTogether    [支払いを一度だけ数える](../題材の説明.md#知らせと支払い)、[知らせの行き先と重複](../題材の説明.md#知らせと支払い)。同じ番号の速報と確定は、同じ支払いに結び付く
//   atMostTwo       [支払いを一度だけ数える](../題材の説明.md#知らせと支払い)、[二重計上と誤結合を防ぐ](../機能/支払いの記録.md#約束すること)。支払いは、二件を超えない
//   eachOnce        [知らせの行き先と重複](../題材の説明.md#知らせと支払い)。同じ一件の知らせは、一度だけ残る
//   alwaysPlaced    [知らせの行き先と重複](../題材の説明.md#知らせと支払い)。残した知らせには、行き先が必ず一つある
//
// 同じ店で、同じ日に、同じ金額の買い物を二度した。領収書は一枚。明細は、番号1の速報と確定、番号2の速報と確定の四つである。
// 四つは別の受け渡しで届き、順は入れ替わり、何度でも届く。同時に動く処理は二つ。読む、確定する、の間で、どこでも止まる。
// 捨てたもの：番号の無い明細と日付のずれ（[知らせのまとめ方](../形式検証/検証の記録.md#届いた知らせを三つのパターンでまとめる)）、金額の違い、槙野の答え（[知らせのまとめ方](../形式検証/検証の記録.md#届いた知らせを三つのパターンでまとめる)、[取り込みと締め](../形式検証/検証の記録.md#明細の取り込み返金決定締めることが重なり遅れた処理も確定する)）。
//
//   quint verify "速報と確定の取り込みの重なり.qnt" --backend=tlc --invariants numbersApart sameTogether atMostTwo eachOnce alwaysPlaced → 違反なし
//   quint test "速報と確定の取り込みの重なり.qnt" → 重なりが起きる例
module pending_and_posted {
  // どの仕組みを当てるか。
  //   rereads    [ロック後の読み直し](../全体.md#一つずつ確定する)。ロックを得た後に、残っている知らせを読み直す
  //   together   [一括確定](../全体.md#一つずつ確定する)。知らせと行き先を、一度に確定する
  //   byNumber   同じ番号の知らせがあれば、その支払いに結び付ける
  //   onceEach   同じ知らせがもう残っていれば、足さない
  type Design = { rereads: bool, together: bool, byNumber: bool, onceEach: bool }
  pure val ALL: Design = { rereads: true, together: true, byNumber: true, onceEach: true }
  // 知らせ。0 は領収書。11 と 12 は番号1の速報と確定、21 と 22 は番号2の速報と確定
  pure val NOTICES: Set[int] = Set(0, 11, 12, 21, 22)
  pure val JOBS: Set[int] = Set(1, 2)
  pure def number(n: int): int = n / 10
  // place 行き先。NONE は残していない、WAIT は確認待ち、OPEN は行き先がまだ無い、1以上は支払いの番号
  pure val NONE = 0
  pure val WAIT = -1
  pure val OPEN = -2
  type Job = { on: bool, notice: int, seen: int -> int }
  var place: int -> int
  var copies: int -> int        // 残した件数
  var jobs: int -> Job
  var last: int                 // 最後に使った支払いの番号

  pure def inside(p: int -> int, x: int): Set[int] = NOTICES.filter(n => p.get(n) == x)
  pure def payments(p: int -> int): Set[int] = NOTICES.map(n => p.get(n)).filter(x => x > 0)
  // 行き先を決める。0 を返せば、新しい支払いを作る。
  pure def decide(d: Design, p: int -> int, n: int): int = {
    val sameNumber = NOTICES.filter(m => n > 0 and m > 0 and m != n and number(m) == number(n) and p.get(m) != NONE and p.get(m) != OPEN)
    val free = payments(p).filter(x => if (n == 0) not(inside(p, x).contains(0)) else inside(p, x) == Set(0))
    if (d.byNumber and sameNumber != Set()) sameNumber.fold(WAIT, (a, m) => p.get(m))
    else if (free.size() == 1) free.fold(0, (a, x) => x)
    else if (free.size() > 1) WAIT
    else 0
  }
  action init = all {
    place' = NOTICES.mapBy(_ => NONE), copies' = NOTICES.mapBy(_ => 0), jobs' = JOBS.mapBy(_ => { on: false, notice: 0, seen: NOTICES.mapBy(_ => NONE) }), last' = 0,
  }
  action start(j: int, n: int): bool = all {
    not(jobs.get(j).on), copies.get(n) < 2, jobs' = jobs.set(j, { on: true, notice: n, seen: place }), place' = place, copies' = copies, last' = last,
  }
  action commit(d: Design, j: int): bool = {
    val n = jobs.get(j).notice
    val known = if (d.rereads) place else jobs.get(j).seen
    val skip = d.onceEach and known.get(n) != NONE
    val goal = decide(d, known, n)
    all {
      jobs.get(j).on, last < 5, jobs' = jobs.set(j, { ...jobs.get(j), on: false }),
      if (skip) all { place' = place, copies' = copies, last' = last }
      else all {
        copies' = copies.set(n, copies.get(n) + 1), last' = if (d.together and goal == 0) last + 1 else last,
        place' = place.set(n, if (not(d.together)) OPEN else if (goal == 0) last + 1 else goal),
      },
    }
  }
  // 一度に確定しないなら、行き先は後から決める。
  action placeLater(d: Design, n: int): bool = {
    val goal = decide(d, place, n)
    all { place.get(n) == OPEN, last < 5, place' = place.set(n, if (goal == 0) last + 1 else goal), last' = if (goal == 0) last + 1 else last, copies' = copies, jobs' = jobs }
  }
  action stop(j: int): bool = all { jobs.get(j).on, jobs' = jobs.set(j, { ...jobs.get(j), on: false }), place' = place, copies' = copies, last' = last }
  action stutter = all { place' = place, copies' = copies, jobs' = jobs, last' = last }
  action stepBy(d: Design): bool = {
    nondet j = JOBS.oneOf()
    nondet n = NOTICES.oneOf()
    any { start(j, n), commit(d, j), placeLater(d, n), stop(j), stutter }
  }

  action step = stepBy(ALL)
  pure val LINES: Set[int] = Set(11, 12, 21, 22)
  val numbersApart = LINES.forall(a => LINES.forall(b => number(a) == number(b) or place.get(a) < 1 or place.get(a) != place.get(b)))
  val sameTogether = LINES.forall(a => LINES.forall(b => number(a) != number(b) or place.get(a) == NONE or place.get(b) == NONE or place.get(a) == place.get(b)))
  val atMostTwo = payments(place).size() <= 2
  val eachOnce = NOTICES.forall(n => copies.get(n) <= 1)
  val alwaysPlaced = NOTICES.forall(n => place.get(n) != OPEN)

  // 番号の違う速報二つを、二つの処理が同時に受ける。別の支払いになる。
  run twoPendingTest = init.then(start(1, 0)).then(commit(ALL, 1)).then(start(1, 11)).then(start(2, 21)).then(commit(ALL, 1)).then(commit(ALL, 2)).expect(payments(place).size() == 2)
  // 確定が先に届いても、後から届いた速報は同じ支払いに結び付く。
  run postedFirstTest = init.then(start(1, 12)).then(commit(ALL, 1)).then(start(1, 11)).then(commit(ALL, 1)).expect(payments(place).size() == 1)
  // 明細が二件とも先に届いた後の領収書は、確認待ちになる。
  run receiptLastTest = init.then(start(1, 11)).then(commit(ALL, 1)).then(start(1, 21)).then(commit(ALL, 1)).then(start(1, 0)).then(commit(ALL, 1)).expect(place.get(0) == WAIT)
}
