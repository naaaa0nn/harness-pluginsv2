// 番号のある速報と確定が、領収書の記録と重なり、二度届き、途中で止まっても、二度の買い物が二件のままか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「速報と確定の取り込みの重なり.qnt」にある。
//
//   quint verify "速報と確定の取り込みの重なり_直す前.qnt" --backend=tlc --step=stepNotReread --invariants numbersApart atMostTwo eachOnce
//     → 違反。番号の違う速報二つが同時に届き、どちらも「領収書だけの支払いがある」と見て、同じ支払いに結び付いた。領収書と速報が重なると三件になり、同じ速報が重なると二度残った。
//   quint verify "速報と確定の取り込みの重なり_直す前.qnt" --backend=tlc --step=stepTwoSteps --invariants alwaysPlaced
//     → 違反。知らせを残して止まり、行き先の無い知らせができた。
//   quint verify "速報と確定の取り込みの重なり_直す前.qnt" --backend=tlc --step=stepIgnoresNumber --invariants sameTogether
//     → 違反。番号1の確定が、番号1の速報とは別の支払いになった。
//   quint verify "速報と確定の取り込みの重なり_直す前.qnt" --backend=tlc --step=stepKeepsAgain --invariants eachOnce
//     → 違反。同じ速報が二度残った。
module pending_and_posted_before {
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

  // 読んだ時の知らせのまま、行き先を決める。
  action stepNotReread = stepBy({ ...ALL, rereads: false })
  // 知らせだけを残し、行き先は後から決める。
  action stepTwoSteps = stepBy({ ...ALL, together: false })
  // 同じ番号の知らせがあっても、候補だけで決める。
  action stepIgnoresNumber = stepBy({ ...ALL, byNumber: false })
  // 同じ知らせが、もう一度届いたら足す。
  action stepKeepsAgain = stepBy({ ...ALL, onceEach: false })
  action step = stepNotReread
  pure val LINES: Set[int] = Set(11, 12, 21, 22)
  val numbersApart = LINES.forall(a => LINES.forall(b => number(a) == number(b) or place.get(a) < 1 or place.get(a) != place.get(b)))
  val sameTogether = LINES.forall(a => LINES.forall(b => number(a) != number(b) or place.get(a) == NONE or place.get(b) == NONE or place.get(a) == place.get(b)))
  val atMostTwo = payments(place).size() <= 2
  val eachOnce = NOTICES.forall(n => copies.get(n) <= 1)
  val alwaysPlaced = NOTICES.forall(n => place.get(n) != OPEN)
}
