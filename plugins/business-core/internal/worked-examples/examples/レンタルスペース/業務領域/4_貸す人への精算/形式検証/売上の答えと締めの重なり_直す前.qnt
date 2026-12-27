// 売上の答え、締め、締めのやり直しが重なったとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「売上の答えと締めの重なり.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module answers_and_closing_before {
  type Answer = { sales: int, undecided: int }
  type Closing = { busy: bool, month: int, arrived: Set[int], loaded: int }
  type Result = { excluded: bool, sales: int, settled: int, missing: bool, before: int, after: int }
  pure val FEE: Answer = { sales: 3, undecided: 0 }     // 答えが無い時の、利用料
  pure val CHOICES: Set[Answer] = Set({ sales: 3, undecided: 0 }, { sales: 3, undecided: 1 }, { sales: 3, undecided: 2 }, { sales: 2, undecided: 0 }, { sales: 2, undecided: 1 })
  pure val MONTHS: int = 2
  pure val LAST: int = 2
  pure val PAIR: Set[int] = Set(1, 2)
  pure val IDLE: Closing = { busy: false, month: 0, arrived: Set(), loaded: 0 }
  pure val NONE: Result = { excluded: false, sales: 3, settled: 0, missing: false, before: 0, after: 0 }

  var answers: List[Answer]          // 決まった答え。並びの順が、何度目か
  var arrived: Set[int]              // 届いた答え
  var lists: List[int]               // 月ごとの一覧にある、最後の答えが何度目か
  var late: bool                     // いま締める月の、20日の17時を過ぎた
  var statements: List[int]          // 支払明細を作った月の並び
  var loaded: int                    // 載せた売上
  var closings: int -> Closing
  var last: Result                   // 最後に確定した締めの結果（検査のためだけに持つ）

  pure def pick(xs: List[Answer], n: int): Answer = if (n == 0) FEE else xs[n - 1]
  pure def biggest(s: Set[int]): int = s.fold(0, (m, x) => if (x > m) x else m)
  // この締めの後の、載せた売上。
  pure def loadedAfter(a: Answer, now: int, takeBack: bool): int = {
    val settled = a.sales - a.undecided
    if (now < settled) settled else if (now > a.sales) a.sales else if (takeBack) settled else now
  }

  action init = all {
    answers' = List(), arrived' = Set(), lists' = List(), late' = false, statements' = List(), loaded' = 0,
    closings' = PAIR.mapBy(p => IDLE), last' = NONE,
  }
  action keepAnswers = all { answers' = answers, arrived' = arrived, lists' = lists, late' = late }
  action keepStatements = all { statements' = statements, loaded' = loaded, last' = last }

  // 「返金と請求」が、次の答えを決める。
  action decide(a: Answer): bool = all {
    answers.length() < LAST, answers' = answers.append(a), arrived' = arrived, lists' = lists, late' = late, closings' = closings, keepStatements,
  }
  action arrive(n: int): bool = all {
    n <= answers.length(), arrived' = arrived.union(Set(n)), answers' = answers, lists' = lists, late' = late, closings' = closings, keepStatements,
  }
  // 締める日の0時を過ぎる。前の月の支払明細ができてから、次の月に進む。
  action cutoff = all {
    lists.length() < MONTHS, statements.length() == lists.length(), lists' = lists.append(answers.length()), late' = false,
    answers' = answers, arrived' = arrived, closings' = closings, keepStatements,
  }
  action passDeadline = all {
    lists.length() > 0, not(late), late' = true, answers' = answers, arrived' = arrived, lists' = lists, closings' = closings, keepStatements,
  }

  action read(p: int): bool = all {
    not(closings.get(p).busy), lists.length() > statements.length(),
    closings' = closings.set(p, { busy: true, month: lists.length(), arrived: arrived, loaded: loaded }), keepAnswers, keepStatements,
  }
  action commit(p: int, useArrived: bool, takeBack: bool, statementAsRead: bool, excludeAsRead: bool): bool = commitWith(p, useArrived, statementAsRead, excludeAsRead, (a, now) => loadedAfter(a, now, takeBack))
  // 載せる額の求め方を、引数で受け取る。
  action commitWith(p: int, useArrived: bool, statementAsRead: bool, excludeAsRead: bool, newLoaded: (Answer, int) => int): bool = {
    val c = closings.get(p)
    val already = not(statementAsRead) and statements.length() >= c.month
    val have = if (excludeAsRead) c.arrived else arrived
    val wanted = lists[c.month - 1]
    val used = if (useArrived) biggest(have) else wanted
    val missing = used != 0 and not(have.contains(used))
    val target = pick(answers, wanted)
    val now = if (statementAsRead) c.loaded else loaded
    val after = if (missing) now else newLoaded(pick(answers, used), now)
    all {
      c.busy, closings' = closings.set(p, IDLE), keepAnswers,
      // すでに支払明細があるか、20日の17時より前に答えが足りなければ、何も足さない。
      if (already or (missing and not(late))) keepStatements
      else all {
        statements' = statements.append(c.month), loaded' = loaded + after - now,
        last' = { excluded: missing, sales: target.sales, settled: target.sales - target.undecided,
                  missing: wanted != 0 and not(arrived.contains(wanted)), before: loaded, after: loaded + after - now },
      },
    }
  }
  action stutter = all { keepAnswers, keepStatements, closings' = closings }

  action steps(useArrived: bool, takeBack: bool, statementAsRead: bool, excludeAsRead: bool): bool = {
    nondet p = PAIR.oneOf()
    nondet a = CHOICES.oneOf()
    nondet n = 1.to(LAST).oneOf()
    any { decide(a), arrive(n), cutoff, passDeadline, read(p), commit(p, useArrived, takeBack, statementAsRead, excludeAsRead), stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = steps(false, false, false, false)

  val notLessThanSettled = statements.length() > 0 and not(last.excluded) implies last.after >= last.settled
  val notMoreThanNow = statements.length() > 0 and not(last.excluded) implies last.after <= last.sales
  // 新しく載せるのは、額の決まった売上までである。
  val noUndecidedPaid = last.after > last.before implies last.after <= last.settled
  // 載せた売上が減るのは、いまの売上そのものが、それより少ない時だけである。
  val noTakeBackUndecided = last.after < last.before implies last.after == last.sales
  val excludedOnlyWhenMissing = last.excluded implies last.missing
  val onePerMonth = statements.indices().forall(i => statements[i] == i + 1)

  // 一覧と照らさず、届いている答えのうち最後のものを使う。
  action stepUseArrived = steps(true, false, false, false)
  // 額が決まらなくなって額の決まった売上が減ったら、決まる前に引く。
  action stepTakeBack = steps(false, true, false, false)
  // 支払明細がまだ無いかを、確定する時に確かめ直さない。
  action stepStatementAsRead = steps(false, false, true, false)
  // 外すと決めた後に答えが届いたかを、確定する時に確かめ直さない。
  action stepExcludeAsRead = steps(false, false, false, true)
  action others(p: int, a: Answer, n: int): bool = any { decide(a), arrive(n), cutoff, passDeadline, read(p), stutter }
  // 決まっていない額も、先に載せる。
  action stepPayUndecided = {
    nondet p = PAIR.oneOf()
    nondet a = CHOICES.oneOf()
    nondet n = 1.to(LAST).oneOf()
    any { others(p, a, n), commitWith(p, false, false, false, (x, now) => x.sales) }
  }
  // 前の締めで載せなかった分を、後の締めで足さない。
  action stepNoCatchUp = {
    nondet p = PAIR.oneOf()
    nondet a = CHOICES.oneOf()
    nondet n = 1.to(LAST).oneOf()
    any { others(p, a, n), commitWith(p, false, false, false, (x, now) => if (statements.length() > 0 and now < x.sales - x.undecided) now else loadedAfter(x, now, false)) }
  }
}
