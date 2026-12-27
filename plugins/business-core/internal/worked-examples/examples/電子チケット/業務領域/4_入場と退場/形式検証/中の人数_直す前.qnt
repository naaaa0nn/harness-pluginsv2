// 中の人数.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。
module headcount_before {
  pure val CAP = 3       // 定員

  var inside: int        // 本当に中にいる人数
  var waiting: int       // 入場を記録し、まだ入口を通っていない人数
  var count: int         // 端末が求めた、中の人数
  var fresh: bool        // 数え直してから、入場も数え落としも無いか

  action init = all { inside' = 0, waiting' = 0, count' = 0, fresh' = true }

  def mayEnter: bool = count < CAP
  def max(a: int, b: int): int = if (a > b) a else b

  // 入場を記録する。二つの列で続けて記録し、まだだれも通っていないことがある。
  action admit = all { mayEnter, waiting < 2, waiting' = waiting + 1, count' = count + 1, inside' = inside, fresh' = false }
  action pass = all { waiting > 0, waiting' = waiting - 1, inside' = inside + 1, count' = count, fresh' = fresh }
  // 記録した後に、入らずに帰る。中の人数は、多いほうにずれる。
  action goHome = all { waiting > 0, waiting' = waiting - 1, inside' = inside, count' = count, fresh' = fresh }
  // 出る。券を見せない人も、人数計が数える。
  action leave = all { inside > 0, inside' = inside - 1, count' = max(0, count - 1), waiting' = waiting, fresh' = fresh }
  // 二人が並んで出るか、人数計が止まって、出た人を数え落とす。
  action leaveUncounted = all { inside > 0, inside' = inside - 1, count' = count, waiting' = waiting, fresh' = false }
  // 入場を止め、記録した人を通し終えてから、二人が別々に数え、多いほうに合わせる。片方は一人少なく数えることがある。
  action recount(low: int): bool = all { waiting == 0, inside >= low, count' = max(inside, inside - low), fresh' = true, inside' = inside, waiting' = waiting }

  action rest = any { pass, goHome, leaveUncounted }
  action recountAny = {
    nondet low = Set(0, 1).oneOf()
    recount(low)
  }

  // 中の人数を見ずに入れる。
  action admitAlways = all { count < CAP + 2, waiting < 2, waiting' = waiting + 1, count' = count + 1, inside' = inside, fresh' = false }
  action stepNoStop = any { admitAlways, leave, rest, recountAny }
  // 人数計でなく、退場の記録を引く。取り違えて退場を補うと、だれも出ていないのに一人減る。
  action fillWrongly = all { count > 0, count' = count - 1, inside' = inside, waiting' = waiting, fresh' = false }
  action stepByExitRecords = any { admit, leave, rest, recountAny, fillWrongly }
  // 記録した時でなく、入口を通った時に足す。
  action admitUncounted = all { mayEnter, waiting < 2, waiting' = waiting + 1, count' = count, inside' = inside, fresh' = false }
  action passCounted = all { waiting > 0, waiting' = waiting - 1, inside' = inside + 1, count' = count + 1, fresh' = fresh }
  action stepCountedAtPassing = any { admitUncounted, passCounted, leave, leaveUncounted, recountAny }
  // 記録した人が通り終える前に、数え直す。
  action recountEarly = all { count' = inside, fresh' = true, inside' = inside, waiting' = waiting }
  action stepRecountEarly = any { admit, leave, rest, recountEarly }
  // 数え直した二つの数の、少ないほうに合わせる。
  action recountLower = {
    nondet low = Set(0, 1).oneOf()
    all { waiting == 0, inside >= low, count' = inside - low, fresh' = true, inside' = inside, waiting' = waiting }
  }
  action stepSmallerCount = any { admit, leave, rest, recountLower }
  // 数え直しても、端末の人数を直さない。
  action recountIgnored = all { waiting == 0, count' = count, fresh' = true, inside' = inside, waiting' = waiting }
  action stepRecountIgnored = any { admit, leave, rest, recountIgnored }
  // 前提：人数計は、出た人より多く数えない。
  action stepMeterCountsMore = any { admit, leave, rest, recountAny, fillWrongly }
  // 前提：数え直す二人のうち一人は、実際より少なく数えない。
  action recountBothLow = all { waiting == 0, inside > 0, count' = inside - 1, fresh' = true, inside' = inside, waiting' = waiting }
  action stepBothCountLow = any { admit, leave, rest, recountBothLow }
  // 前提：入場を記録せずに、人を通さない。
  action passUnrecorded = all { inside + waiting <= CAP, inside' = inside + 1, count' = count, waiting' = waiting, fresh' = false }
  action stepUnrecorded = any { admit, leave, rest, recountAny, passUnrecorded }

  val withinCapacity = inside + waiting <= CAP
  val roomAfterRecount = (fresh and waiting == 0 and inside < CAP) implies mayEnter
}
