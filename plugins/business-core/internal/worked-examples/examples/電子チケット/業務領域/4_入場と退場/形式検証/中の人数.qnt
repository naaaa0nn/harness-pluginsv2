// 人が倒れる危険のあるエリアで、端末と係がだれを取り違えても、本当に中にいる人数が定員を超えないか。
// 決まり：入場と退場の業務知識の「中の人数」「人を入れる」「中の人数を数え直す」。
// 中の人数は、記録した入場から、出口の人数計が数えた人数を引いて求める。退場の記録は使わない。
// だれが、どの券で入るかは写さない。取り違えれば、だれでも入れるからである。
//   withinCapacity     中にいる人と、記録してこれから通る人の合計が、定員を超えない
//   neverCountedLow    端末の数が、中にいる人と、これから通る人の合計より少なくならない
//   roomAfterRecount   数え直した直後に、定員まで空いていれば、入れられる
module headcount {
  var cap: int           // 定員
  var inside: int        // 本当に中にいる人数
  var waiting: int       // 入場を記録し、まだ入口を通っていない人数
  var count: int         // 端末が求めた、中の人数
  var fresh: bool        // 数え直しを始めてから、入場も、入らずに帰ることも、数え落としも無いか
  var counted: int       // 数え直している間の、数えた人数。-1 は、数え直していない

  action start(c: int): bool = all { cap' = c, inside' = 0, waiting' = 0, count' = 0, fresh' = true, counted' = -1 }
  action init = {
    nondet c = Set(3, 4, 5).oneOf()
    start(c)
  }

  def mayEnter: bool = counted < 0 and count < cap
  def max(a: int, b: int): int = if (a > b) a else b

  // 入場を記録する。二つの列で続けて記録し、まだだれも通っていないことがある。
  action admit = all { mayEnter, waiting < 2, waiting' = waiting + 1, count' = count + 1, inside' = inside, cap' = cap, fresh' = false, counted' = counted }
  action pass = all { waiting > 0, waiting' = waiting - 1, inside' = inside + 1, count' = count, cap' = cap, fresh' = fresh, counted' = counted }
  // 記録した後に、入らずに帰る。中の人数は、多いほうにずれる。
  action goHome = all { waiting > 0, waiting' = waiting - 1, inside' = inside, count' = count, cap' = cap, fresh' = false, counted' = counted }
  // 出る。券を見せない人も、人数計が数える。
  action leave = all { inside > 0, inside' = inside - 1, count' = max(0, count - 1), waiting' = waiting, cap' = cap, fresh' = fresh, counted' = if (counted > 0) counted - 1 else counted }
  // 二人が並んで出るか、人数計が止まって、出た人を数え落とす。
  action leaveUncounted = all { inside > 0, inside' = inside - 1, count' = count, waiting' = waiting, cap' = cap, fresh' = false, counted' = counted }
  // 窓口係が数え始める。中にいる人に、記録してまだ通っていない人を足して数える。数えている間は、だれも入れない。
  action startRecount = all { counted < 0, counted' = inside + waiting, fresh' = true, count' = count, inside' = inside, waiting' = waiting, cap' = cap }
  // 数えた人数が入る。数えた後に人数計が数えた人は、引いてある。
  action recount = all { counted >= 0, count' = counted, counted' = -1, fresh' = fresh, inside' = inside, waiting' = waiting, cap' = cap }

  action step = {
    any { admit, pass, goHome, leave, leaveUncounted, startRecount, recount }
  }

  val withinCapacity = inside + waiting <= cap
  val neverCountedLow = inside + waiting <= count
  val roomAfterRecount = (fresh and counted < 0 and inside + waiting < cap) implies mayEnter

  // 正常に終わった例：定員まで入り、一人が出ると、次の一人が入る。
  run nextAfterLeaveTest = start(3).then(3.reps(_ => admit.then(pass))).expect(inside == 3 and not(mayEnter)).then(leave).expect(mayEnter).then(admit).then(pass).expect(inside == 3)
  // 場面に届いた例：残り一人ぶんの時に、一つめの列が記録した。まだ通っていなくても、もう一つの列では入れない。
  run twoLanesTest = start(3).then(2.reps(_ => admit.then(pass))).then(admit).expect(waiting == 1 and inside == 2 and not(mayEnter))
  // 場面に届いた例：数えている間に一人が出る。数えた人数から、その一人を引く。
  run leaveWhileCountingTest = start(3).then(2.reps(_ => admit.then(pass))).then(startRecount).then(leave).expect(not(mayEnter)).then(recount).expect(count == 1 and inside == 1 and mayEnter)
  // 場面に届いた例：出た人を数え落として止まる。数え直すと、また入れる。
  run stoppedThenRecountTest = start(3).then(3.reps(_ => admit.then(pass))).then(leaveUncounted).expect(inside == 2 and not(mayEnter)).then(startRecount).expect(not(mayEnter)).then(recount).expect(mayEnter)
}
