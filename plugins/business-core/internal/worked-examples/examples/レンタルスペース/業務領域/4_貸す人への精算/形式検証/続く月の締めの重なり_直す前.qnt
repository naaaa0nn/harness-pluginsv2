// 続く月の締めが重なるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「続く月の締めの重なり.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module closings_in_a_row_before {
  type Statement = { month: int, added: int }
  type Work = { busy: bool, month: int, last: int, loaded: int }
  pure val MONTHS: int = 3
  pure val BOTH: Set[int] = Set(1, 2)
  pure val IDLE: Work = { busy: false, month: 0, last: 0, loaded: 0 }

  var now: int
  var sales: List[int]             // 月ごとの、締める日の0時より前に決まった売上の合計
  var statements: List[Statement]
  var works: int -> Work

  action init = all { now' = 0, sales' = List(), statements' = List(), works' = BOTH.mapBy(p => IDLE) }
  pure def larger(a: int, b: int): int = if (a > b) a else b
  pure def lastOf(xs: List[Statement]): int = if (xs.length() == 0) 0 else xs[xs.length() - 1].month
  pure def loadedIn(xs: List[Statement]): int = xs.foldl(0, (n, x) => n + x.added)

  action nextMonth(d: int): bool = all {
    now < MONTHS, now' = now + 1, sales' = sales.append((if (now == 0) 0 else sales[now - 1]) + d), statements' = statements, works' = works,
  }
  action read(p: int, m: int): bool = all {
    not(works.get(p).busy), m <= now,
    works' = works.set(p, { busy: true, month: m, last: lastOf(statements), loaded: loadedIn(statements) }),
    now' = now, sales' = sales, statements' = statements,
  }
  action commitWith(p: int, allowed: bool, loaded: int): bool = {
    val m = works.get(p).month
    all {
      works.get(p).busy, works' = works.set(p, IDLE), now' = now, sales' = sales,
      if (allowed) all {
        statements.length() < 5, statements' = statements.append({ month: m, added: larger(sales[m - 1] - loaded, 0) }),
      } else all { statements' = statements },
    }
  }
  // 前の月が最後の一枚か、まだ一枚も無い時だけ確定する。載せた売上も、確定する時に読み直す。
  pure def follows(last: int, m: int): bool = last == 0 or last == m - 1
  action commit(p: int): bool = commitWith(p, follows(lastOf(statements), works.get(p).month), loadedIn(statements))
  action others(p: int, m: int, d: int): bool = any { nextMonth(d), read(p, m) }
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet p = BOTH.oneOf()
    nondet m = 1.to(MONTHS).oneOf()
    nondet d = Set(0, 1).oneOf()
    any { others(p, m, d), commit(p) }
  }

  val monthsInOrder = statements.indices().forall(i => i > 0 implies statements[i].month == statements[i - 1].month + 1)
  // 載せた売上の合計は、最後に締めた月までに決まった売上と同じである。
  val loadedOnce = statements.length() > 0 implies loadedIn(statements) == sales[lastOf(statements) - 1]

  action allOf(commitOf: int => bool): bool = {
    nondet p = BOTH.oneOf()
    nondet m = 1.to(MONTHS).oneOf()
    nondet d = Set(0, 1).oneOf()
    any { others(p, m, d), commitOf(p) }
  }
  // 最後の一枚を、読んだ時のまま使う。
  action stepLastAsRead = allOf(p => commitWith(p, follows(works.get(p).last, works.get(p).month), works.get(p).loaded))
  // すぐ前の月の一枚が無くても、締める。
  action stepSkipMonth = allOf(p => commitWith(p, lastOf(statements) < works.get(p).month, loadedIn(statements)))
  // 後の月の一枚があっても、前の月を締める。
  action stepBackMonth = allOf(p => commitWith(p, follows(lastOf(statements), works.get(p).month) or lastOf(statements) > works.get(p).month, loadedIn(statements)))
}
