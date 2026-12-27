// 前方口の端末が壊れて替わり、人数計の知らせが二度届くか、届かなくても、中の人数を少なく数えないか。
// 確かめる手順：ソフトウェアアーキテクチャの RULE-22、REQ-4、FAIL-3。
// 端末は、入場、人数計の番号、数え直した人数を、媒体と端末の中に書く。替わった端末は、媒体から読む。
//
//   neverCountedLow   端末が求める中の人数は、中にいる人と、記録してこれから通る人の合計より少なくならない
//   withinCapacity    中にいる人と、記録してこれから通る人の合計が、定員を超えない
//
// 人数計は、一人が出るたびに通し番号を付けて送る。線が外れて届かないことも、同じ番号が二度届くこともある。
// 数え直した人数は、中にいる人に、記録してまだ通っていない人を足した数である。人数計が付けた最後の番号を、人数計で見て、一緒に残す。端末がまだ受け取っていない番号も含む。どう数えたかは写さない。
// 定員は2人、出た人の番号は4までである。
//
//   quint verify "端末の交換と中の人数.qnt" --backend=tlc --invariants neverCountedLow withinCapacity → 違反なし
//   quint test "端末の交換と中の人数.qnt"
module headcount_after_replacement {
  pure val CAPACITY: int = 2
  pure val MOST: int = 4                                   // 人数計の番号の上限
  type Store = { base: int, from: int, entries: int, exits: Set[int] }   // 数え直した人数、その時の人数計の番号、その後の入場の件数、受け取った番号
  pure val EMPTY: Store = { base: 0, from: 0, entries: 0, exits: Set() }

  var inside: int            // 本当に中にいる人数
  var waiting: int           // 記録して、まだ通っていない人数
  var left: int              // 人数計が付けた、最後の番号
  var medium: Store          // 媒体の記録
  var device: Store          // いま使う端末の中の記録
  var half: bool             // 媒体に書き、まだ端末の中に書いていない

  pure def headcount(s: Store): int = s.base + s.entries - s.exits.filter(n => n > s.from).size()
  action init = all { inside' = 0, waiting' = 0, left' = 0, medium' = EMPTY, device' = EMPTY, half' = false }
  // 入場を記録する。定員に達していなければ、媒体、端末の中の順に書く。両方に残ってから、人を通す。
  action admit = all { not(half), headcount(device) < CAPACITY, medium' = { ...medium, entries: medium.entries + 1 }, half' = true, device' = device, inside' = inside, waiting' = waiting, left' = left }
  action finishAdmit = all { half, half' = false, device' = medium, waiting' = waiting + 1, medium' = medium, inside' = inside, left' = left }
  action pass = all { waiting > 0, waiting' = waiting - 1, inside' = inside + 1, medium' = medium, device' = device, half' = half, left' = left }
  // 一人が出て、人数計が番号を付ける。知らせは、まだ届いていない。
  action leave = all { inside > 0, left < MOST, inside' = inside - 1, left' = left + 1, waiting' = waiting, medium' = medium, device' = device, half' = half }
  // 番号が届く。遅れても、同じ番号が二度届いてもよい。
  action counterArrives(n: int): bool = {
    val s = { ...medium, exits: medium.exits.union(Set(n)) }
    all { not(half), 1 <= n, n <= left, medium' = s, device' = s, half' = half, inside' = inside, waiting' = waiting, left' = left }
  }
  // 端末が壊れ、予備に替わる。予備は媒体から読む。
  action replace = all { device' = medium, half' = false, medium' = medium, inside' = inside, waiting' = waiting, left' = left }
  // 数え直す。人数計が付けた最後の番号を、人数計で見て、一緒に残す。
  action recount = {
    val s = { base: inside + waiting, from: left, entries: 0, exits: medium.exits }
    all { not(half), medium' = s, device' = s, half' = half, inside' = inside, waiting' = waiting, left' = left }
  }
  action stutter = all { medium' = medium, device' = device, half' = half, inside' = inside, waiting' = waiting, left' = left }
  action step = {
    nondet n = 1.to(MOST).oneOf()
    any { admit, finishAdmit, pass, leave, counterArrives(n), replace, recount, stutter }
  }

  val neverCountedLow = inside + waiting <= headcount(medium)
  val withinCapacity = inside + waiting <= CAPACITY

  action enter: bool = admit.then(finishAdmit).then(pass)
  // 正常に終わった例：二人で定員に達する。一人が出て知らせが届くと、次の一人が入る。
  run nextAfterLeaveTest = init.then(enter).then(enter).then(admit).fail()
  run nextAfterArrivalTest = init.then(enter).then(enter).then(leave).then(counterArrives(1)).then(enter).expect(inside == 2)
  // 場面に届いた例：出た人の番号が届いた後に端末が替わり、同じ番号がもう一度届く。
  run sameNumberAfterReplaceTest = init.then(enter).then(enter).then(leave).then(counterArrives(1)).then(replace).then(counterArrives(1)).expect(headcount(device) == 1)
  // 場面に届いた例：出た人の番号が届く前に、数え直す。その番号は、後から届いても引かない。
  run lateNumberAfterRecountTest = init.then(enter).then(enter).then(leave).then(recount).then(counterArrives(1)).expect(headcount(device) == 1 and inside == 1)
  // 場面に届いた例：媒体に書いた直後に端末が壊れる。人は通していないが、一人と数える。
  run brokenWhileWritingTest = init.then(admit).then(replace).expect(headcount(device) == 1 and inside + waiting == 0)
}
