// 続く月の締めが重なるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「続く月の締めの重なり.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module closings_in_a_row_before {
  type Payment = { at: int, recorded: bool }
  type Statement = { month: int, added: int, payments: Set[int] }
  type Work = { busy: bool, month: int, last: int, loaded: int, payments: Set[int] }
  pure val MONTHS: int = 3
  pure val BOTH: Set[int] = Set(1, 2)
  pure val IDLE: Work = { busy: false, month: 0, last: 0, loaded: 0, payments: Set() }

  var now: int
  var sales: List[int]             // 月ごとの、締める日の0時より前に決まった売上の合計
  var payments: List[Payment]
  var statements: List[Statement]
  var works: int -> Work
  var late: bool                   // 載せるはずの入金を、載せずに締めた（検査のためだけに持つ）

  action init = all { now' = 0, sales' = List(), payments' = List(), statements' = List(), works' = BOTH.mapBy(p => IDLE), late' = false }
  pure def lastOf(xs: List[Statement]): int = if (xs.length() == 0) 0 else xs[xs.length() - 1].month
  pure def loadedIn(xs: List[Statement]): int = xs.foldl(0, (n, x) => n + x.added)
  pure def paid(xs: List[Statement]): Set[int] = xs.foldl(Set(), (s, x) => s.union(x.payments))
  // 時刻 t より前に受け取り、記録され、まだ載っていない入金。
  pure def due(ps: List[Payment], xs: List[Statement], t: int): Set[int] = ps.indices().filter(i => ps[i].recorded and ps[i].at < t and not(i.in(paid(xs))))

  action nextMonth(d: int): bool = all {
    now < MONTHS, now' = now + 1, sales' = sales.append((if (now == 0) 0 else sales[now - 1]) + d), payments' = payments, statements' = statements, works' = works, late' = late,
  }
  action receive = all {
    payments.length() < 2, payments' = payments.append({ at: now, recorded: false }), now' = now, sales' = sales, statements' = statements, works' = works, late' = late,
  }
  action record(i: int): bool = all {
    i < payments.length(), not(payments[i].recorded), payments' = payments.replaceAt(i, { ...payments[i], recorded: true }),
    now' = now, sales' = sales, statements' = statements, works' = works, late' = late,
  }
  action read(p: int, m: int): bool = all {
    not(works.get(p).busy), m <= now,
    works' = works.set(p, { busy: true, month: m, last: lastOf(statements), loaded: loadedIn(statements), payments: due(payments, statements, m) }),
    now' = now, sales' = sales, payments' = payments, statements' = statements, late' = late,
  }
  action commitWith(p: int, allowed: bool, loaded: int, taking: Set[int]): bool = {
    val m = works.get(p).month
    all {
      works.get(p).busy, works' = works.set(p, IDLE), now' = now, sales' = sales, payments' = payments,
      if (allowed) all {
        statements.length() < 5, statements' = statements.append({ month: m, added: sales[m - 1] - loaded, payments: taking }),
        late' = (late or taking != due(payments, statements, m)),
      } else all { statements' = statements, late' = late },
    }
  }
  // 前の月が最後の一枚か、まだ一枚も無い時だけ確定する。載せた売上も入金も、確定する時に読み直す。
  pure def follows(last: int, m: int): bool = last == 0 or last == m - 1
  action commit(p: int): bool = commitWith(p, follows(lastOf(statements), works.get(p).month), loadedIn(statements), due(payments, statements, works.get(p).month))
  action others(p: int, m: int, i: int, d: int): bool = any { nextMonth(d), receive, record(i), read(p, m) }
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet p = BOTH.oneOf()
    nondet m = 1.to(MONTHS).oneOf()
    nondet i = Set(0, 1).oneOf()
    nondet d = Set(-1, 1).oneOf()
    any { others(p, m, i, d), commit(p) }
  }

  val monthsInOrder = statements.indices().forall(i => i > 0 implies statements[i].month == statements[i - 1].month + 1)
  // 載せた売上の合計は、最後に締めた月までに決まった売上と同じである。
  val loadedOnce = statements.length() > 0 implies loadedIn(statements) == sales[lastOf(statements) - 1]
  val paymentOnce = statements.indices().forall(i => statements.indices().forall(j => i != j implies statements[i].payments.intersect(statements[j].payments) == Set()))
  // 0時より前に受け取って記録された入金を、その月に入れ、0時ちょうどか後の入金は入れない。
  val paymentOnTime = not(late)

  action allOf(commitOf: int => bool): bool = {
    nondet p = BOTH.oneOf()
    nondet m = 1.to(MONTHS).oneOf()
    nondet i = Set(0, 1).oneOf()
    nondet d = Set(-1, 1).oneOf()
    any { others(p, m, i, d), commitOf(p) }
  }
  def taking(p: int): Set[int] = due(payments, statements, works.get(p).month)
  // 最後の一枚を、読んだ時のまま使う。
  action stepLastAsRead = allOf(p => commitWith(p, follows(works.get(p).last, works.get(p).month), works.get(p).loaded, taking(p)))
  // すぐ前の月の一枚が無くても、締める。
  action stepSkipMonth = allOf(p => commitWith(p, lastOf(statements) < works.get(p).month, loadedIn(statements), taking(p)))
  // 後の月の一枚があっても、前の月を締める。
  action stepBackMonth = allOf(p => commitWith(p, follows(lastOf(statements), works.get(p).month) or lastOf(statements) > works.get(p).month, loadedIn(statements), taking(p)))
  // 入金を、読んだ時のまま使う。
  action stepPaymentsAsRead = allOf(p => commitWith(p, follows(lastOf(statements), works.get(p).month), loadedIn(statements), works.get(p).payments))
  // 0時ちょうどの入金も、その月に入れる。
  action stepAtMidnight = allOf(p => commitWith(p, follows(lastOf(statements), works.get(p).month), loadedIn(statements), due(payments, statements, works.get(p).month + 1)))
}
