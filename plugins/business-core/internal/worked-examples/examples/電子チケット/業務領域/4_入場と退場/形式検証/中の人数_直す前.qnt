// 中の人数.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。
module headcount_before {
  pure val CAP = 3       // 定員

  var inside: int        // 本当に中にいる人数
  var waiting: int       // 入場を記録し、まだ入口を通っていない人数
  var count: int         // 端末が求めた、中の人数
  var fresh: bool        // 数え直してから、入場も、入らずに帰ることも、数え落としも無いか

  action init = all { inside' = 0, waiting' = 0, count' = 0, fresh' = true }

  def mayEnter: bool = count < CAP
  def max(a: int, b: int): int = if (a > b) a else b

  // 入場を記録する。二つの列で続けて記録し、まだだれも通っていないことがある。
  action admit = all { mayEnter, waiting < 2, waiting' = waiting + 1, count' = count + 1, inside' = inside, fresh' = false }
  action pass = all { waiting > 0, waiting' = waiting - 1, inside' = inside + 1, count' = count, fresh' = fresh }
  // 記録した後に、入らずに帰る。中の人数は、多いほうにずれる。
  action goHome = all { waiting > 0, waiting' = waiting - 1, inside' = inside, count' = count, fresh' = false }
  // 出る。券を見せない人も、人数計が数える。
  action leave = all { inside > 0, inside' = inside - 1, count' = max(0, count - 1), waiting' = waiting, fresh' = fresh }
  // 二人が並んで出るか、人数計が止まって、出た人を数え落とす。
  action leaveUncounted = all { inside > 0, inside' = inside - 1, count' = count, waiting' = waiting, fresh' = false }
  // 数えた人数が入る。中にいる人に、記録してまだ通っていない人を足した数である。
  action recount = all { count' = inside + waiting, fresh' = true, inside' = inside, waiting' = waiting }

  action rest = any { pass, goHome, leaveUncounted }

  // 中の人数を見ずに入れる。
  action admitAlways = all { count < CAP + 2, waiting < 2, waiting' = waiting + 1, count' = count + 1, inside' = inside, fresh' = false }
  action stepNoStop = any { admitAlways, leave, rest, recount }
  // 人数計でなく、退場の記録を引く。取り違えて退場を補うと、だれも出ていないのに一人減る。
  action fillWrongly = all { count > 0, count' = count - 1, inside' = inside, waiting' = waiting, fresh' = false }
  action stepByExitRecords = any { admit, leave, rest, recount, fillWrongly }
  // 記録した時でなく、入口を通った時に足す。
  action admitUncounted = all { mayEnter, waiting < 2, waiting' = waiting + 1, count' = count, inside' = inside, fresh' = false }
  action passCounted = all { waiting > 0, waiting' = waiting - 1, inside' = inside + 1, count' = count + 1, fresh' = fresh }
  action stepCountedAtPassing = any { admitUncounted, passCounted, leave, leaveUncounted, recount }
  // 数え直しても、端末の人数を直さない。
  action recountIgnored = all { count' = count, fresh' = true, inside' = inside, waiting' = waiting }
  action stepRecountIgnored = any { admit, leave, rest, recountIgnored }
  // 前提：人数計は、出た人より多く数えない。
  action stepMeterCountsMore = any { admit, leave, rest, recount, fillWrongly }

  val withinCapacity = inside + waiting <= CAP
  val roomAfterRecount = (fresh and inside + waiting < CAP) implies mayEnter
}
