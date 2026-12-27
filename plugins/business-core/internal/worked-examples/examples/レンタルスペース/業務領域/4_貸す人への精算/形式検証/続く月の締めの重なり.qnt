// 続く月の締めが同時に動いても、どの売上も一度だけ載り、支払明細が月の順に続くか。
// 確かめる決まりと、性質の名前：
//   貸す人への精算の業務知識「月を締める」、貸す人への精算の永続化 BDD-HOST-PAYOUT-018、BDD-HOST-PAYOUT-019  monthsInOrder、loadedOnce
//
// 月は3つで、三つの月の締めがどれも止まっていて、まとめて動くことがある。時刻 m は、m 番目の月を締める日の0時である。
// 締めは、読む一歩と確定する一歩に分け、二つまで重なる。最初の一枚は、どの月でもよい。それまでの月の予約は、その一枚に入る。
// 捨てたもの：仲介手数料、まだ決まっていない額、答えの遅れ、売上が減ること（売上の答えと締めの重なりで調べる）。売上は、締める日の0時より前に決まった額の合計で表した。
//
//   quint verify "続く月の締めの重なり.qnt" --backend=tlc --invariants monthsInOrder loadedOnce
//   quint test "続く月の締めの重なり.qnt"
module closings_in_a_row {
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
  action step = {
    nondet p = BOTH.oneOf()
    nondet m = 1.to(MONTHS).oneOf()
    nondet d = Set(0, 1).oneOf()
    any { others(p, m, d), commit(p) }
  }

  val monthsInOrder = statements.indices().forall(i => i > 0 implies statements[i].month == statements[i - 1].month + 1)
  // 載せた売上の合計は、最後に締めた月までに決まった売上と同じである。
  val loadedOnce = statements.length() > 0 implies loadedIn(statements) == sales[lastOf(statements) - 1]

  // 前件に届く例
  // 二つの月の締めが、どちらも一枚も無いと読む。後の月は、前の月の続きとして計算し直す（BDD-HOST-PAYOUT-019）。
  run recountTest = init.then(nextMonth(1)).then(nextMonth(1)).then(read(1, 2)).then(read(2, 1)).then(commit(2)).then(commit(1)).expect(statements.length() == 2 and statements[1].added == 1)
  // 後の月が先に確定すれば、前の月の分もそこに入り、前の月は締めない。
  run laterFirstTest = init.then(nextMonth(1)).then(nextMonth(1)).then(read(1, 1)).then(read(2, 2)).then(commit(2)).then(commit(1)).expect(statements.length() == 1 and statements[0].added == 2)
}
