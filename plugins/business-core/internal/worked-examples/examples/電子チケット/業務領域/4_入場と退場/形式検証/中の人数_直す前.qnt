// 中の人数.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。
module headcount_before {
  pure val CAP = 3       // 定員

  var inside: int        // 本当に中にいる人数
  var waiting: int       // 入場を記録し、まだ入口を通っていない人数
  var count: int         // 端末が求めた、中の人数
  var fresh: bool        // 数え直しを始めてから、入場も、入らずに帰ることも、数え落としも無いか
  var counted: int       // 数え直している間の、数えた人数。-1 は、数え直していない

  action init = all { inside' = 0, waiting' = 0, count' = 0, fresh' = true, counted' = -1 }

  def mayEnter: bool = counted < 0 and count < CAP
  def max(a: int, b: int): int = if (a > b) a else b

  // 入場を記録する。二つの列で続けて記録し、まだだれも通っていないことがある。
  action admit = all { mayEnter, waiting < 2, waiting' = waiting + 1, count' = count + 1, inside' = inside, fresh' = false, counted' = counted }
  action pass = all { waiting > 0, waiting' = waiting - 1, inside' = inside + 1, count' = count, fresh' = fresh, counted' = counted }
  // 記録した後に、入らずに帰る。中の人数は、多いほうにずれる。
  action goHome = all { waiting > 0, waiting' = waiting - 1, inside' = inside, count' = count, fresh' = false, counted' = counted }
  // 出る。券を見せない人も、人数計が数える。
  action leave = all { inside > 0, inside' = inside - 1, count' = max(0, count - 1), waiting' = waiting, fresh' = fresh, counted' = if (counted > 0) counted - 1 else counted }
  // 二人が並んで出るか、人数計が止まって、出た人を数え落とす。
  action leaveUncounted = all { inside > 0, inside' = inside - 1, count' = count, waiting' = waiting, fresh' = false, counted' = counted }
  // 窓口係が数え始める。中にいる人に、記録してまだ通っていない人を足して数える。数えている間は、だれも入れない。
  action startRecount = all { counted < 0, counted' = inside + waiting, fresh' = true, count' = count, inside' = inside, waiting' = waiting }
  // 数えた人数が入る。数えた後に人数計が数えた人は、引いてある。
  action recount = all { counted >= 0, count' = counted, counted' = -1, fresh' = fresh, inside' = inside, waiting' = waiting }

  action rest = any { pass, goHome, leaveUncounted }

  // 中の人数を見ずに入れる。
  action admitAlways = all { count < CAP + 2, waiting < 2, waiting' = waiting + 1, count' = count + 1, inside' = inside, fresh' = false, counted' = counted }
  action stepNoStop = any { admitAlways, leave, rest, startRecount, recount }
  // 人数計でなく、退場の記録を引く。取り違えて退場を補うと、だれも出ていないのに一人減る。
  action fillWrongly = all { count > 0, count' = count - 1, inside' = inside, waiting' = waiting, fresh' = false, counted' = counted }
  action stepByExitRecords = any { admit, leave, rest, startRecount, recount, fillWrongly }
  // 記録した時でなく、入口を通った時に足す。
  action admitUncounted = all { mayEnter, waiting < 2, waiting' = waiting + 1, count' = count, inside' = inside, fresh' = false, counted' = counted }
  action passCounted = all { waiting > 0, waiting' = waiting - 1, inside' = inside + 1, count' = count + 1, fresh' = fresh, counted' = counted }
  action stepCountedAtPassing = any { admitUncounted, passCounted, leave, leaveUncounted, startRecount, recount }
  // 数え直しても、端末の人数を直さない。
  action recountIgnored = all { counted >= 0, counted' = -1, count' = count, fresh' = fresh, inside' = inside, waiting' = waiting }
  action stepRecountIgnored = any { admit, leave, rest, startRecount, recountIgnored }
  // 数え直している間も、入れる。
  action admitWhileCounting = all { count < CAP, waiting < 2, waiting' = waiting + 1, count' = count + 1, inside' = inside, fresh' = false, counted' = counted }
  action stepAdmitWhileCounting = any { admitWhileCounting, leave, rest, startRecount, recount }
  // 前提：人数計は、出た人より多く数えない。
  action stepMeterCountsMore = any { admit, leave, rest, startRecount, recount, fillWrongly }

  val withinCapacity = inside + waiting <= CAP
  val roomAfterRecount = (fresh and counted < 0 and inside + waiting < CAP) implies mayEnter
}
