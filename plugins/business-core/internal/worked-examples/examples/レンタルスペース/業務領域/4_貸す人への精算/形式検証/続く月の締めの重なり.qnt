// 続く月の締めが同時に動き、その途中で入金が記録されても、どの売上も入金も一度だけ載り、月の順に続くか。
// 確かめる決まりと、性質の名前：
//   貸す人への精算の業務知識「月を締める」、貸す人への精算の永続化 BDD-HOST-PAYOUT-018、BDD-HOST-PAYOUT-019  monthsInOrder、loadedOnce
//   貸す人への精算の業務知識 状態不変条件2「貸す人からの入金は、一度だけ載る」                                paymentOnce
//   貸す人への精算の永続化 BDD-HOST-PAYOUT-025                                                               paymentOnTime
//
// 月は3つで、三つの月の締めがどれも止まっていて、まとめて動くことがある。時刻 m は、m 番目の月を締める日の0時である。
// 0時ちょうどに受け取った入金は、次の月に入れる。入金は二件までで、受け取ってから記録されるまで、いくらでも遅れる。
// 締めは、読む一歩と確定する一歩に分け、二つまで重なる。最初の一枚は、どの月でもよい。それまでの月の予約は、その一枚に入る。
// 捨てたもの：仲介手数料、繰り越し、まだ決まっていない額、答えの遅れ（ほかのモデルで調べる）。売上は、締める日の0時までに決まった額の合計で表した。
//
//   quint verify "続く月の締めの重なり.qnt" --backend=tlc --invariants monthsInOrder loadedOnce paymentOnce paymentOnTime
//   quint test "続く月の締めの重なり.qnt"
module closings_in_a_row {
  type Payment = { at: int, recorded: bool }
  type Statement = { month: int, added: int, payments: Set[int] }
  type Work = { busy: bool, month: int, last: int, loaded: int, payments: Set[int] }
  pure val MONTHS: int = 3
  pure val BOTH: Set[int] = Set(1, 2)
  pure val IDLE: Work = { busy: false, month: 0, last: 0, loaded: 0, payments: Set() }

  var now: int
  var sales: List[int]             // 月ごとの、締める日の0時までに決まった売上の合計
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
  action step = {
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

  // 前件に届く例
  // 二つの月の締めが、どちらも一枚も無いと読む。後の月は、前の月の続きとして計算し直す（BDD-HOST-PAYOUT-019）。
  run recountTest = init.then(nextMonth(1)).then(nextMonth(1)).then(read(1, 2)).then(read(2, 1)).then(commit(2)).then(commit(1)).expect(statements.length() == 2 and statements[1].added == 1)
  // 後の月が先に確定すれば、前の月の分もそこに入り、前の月は締めない。
  run laterFirstTest = init.then(nextMonth(1)).then(nextMonth(1)).then(read(1, 1)).then(read(2, 2)).then(commit(2)).then(commit(1)).expect(statements.length() == 1 and statements[0].added == 2)
  // 0時より前に受け取った入金が、締めの途中で記録される（BDD-HOST-PAYOUT-025）。
  run recordedDuringTest = init.then(receive).then(nextMonth(1)).then(read(1, 1)).then(record(0)).then(commit(1)).expect(statements[0].payments == Set(0))
  // 0時ちょうどに受け取った入金は、次の月に入る。
  run atMidnightTest = init.then(nextMonth(1)).then(receive).then(record(0)).then(read(1, 1)).then(commit(1)).expect(statements[0].payments == Set())
    .then(nextMonth(1)).then(read(1, 2)).then(commit(1)).expect(statements[1].payments == Set(0))
}
