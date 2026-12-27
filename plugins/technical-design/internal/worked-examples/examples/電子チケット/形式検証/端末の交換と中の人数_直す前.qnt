// 端末の交換と中の人数.qnt の手順を、一つずつ変える。w が、変えた手順の名前である。asAgreed は、今の設計と同じに動く。
// 状態と性質の意味は、端末の交換と中の人数.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module headcount_after_replacement_before {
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
  action admit(w: str): bool = all {
    not(half), headcount(device) < CAPACITY, inside' = inside, left' = left,
    // passFirst は、端末の中にだけ書いて人を通し、媒体には後で書く。
    if (w == "passFirst") all { device' = { ...device, entries: device.entries + 1 }, half' = true, medium' = medium, waiting' = waiting + 1 }
    else all { medium' = { ...medium, entries: medium.entries + 1 }, half' = true, device' = device, waiting' = waiting },
  }
  action finishAdmit(w: str): bool = all {
    half, half' = false, if (w == "passFirst") all { medium' = device, device' = device, waiting' = waiting } else all { device' = medium, medium' = medium, waiting' = waiting + 1 },
    inside' = inside, left' = left,
  }
  action pass = all { waiting > 0, waiting' = waiting - 1, inside' = inside + 1, medium' = medium, device' = device, half' = half, left' = left }
  // 一人が出て、人数計が番号を付ける。知らせは、まだ届いていない。
  action leave = all { inside > 0, left < MOST, inside' = inside - 1, left' = left + 1, waiting' = waiting, medium' = medium, device' = device, half' = half }
  // 番号が届く。遅れても、同じ番号が二度届いてもよい。
  action counterArrives(w: str, n: int): bool = {
    // twiceCounted は、同じ番号でも、届くたびに、もう一人が出たと数える。
    val s = if (w == "twiceCounted" and medium.exits.contains(n)) { ...medium, base: medium.base - 1 } else { ...medium, exits: medium.exits.union(Set(n)) }
    all { not(half), 1 <= n, n <= left, medium' = s, device' = s, half' = half, inside' = inside, waiting' = waiting, left' = left }
  }
  // 端末が壊れ、予備に替わる。予備は媒体から読む。
  action replace(w: str): bool = {
    val s = if (w == "recountNotCarried") { ...medium, base: 0, entries: 0 } else if (w == "spareEmpty") EMPTY else medium
    all { device' = s, half' = false, medium' = s, inside' = inside, waiting' = waiting, left' = left }
  }
  // 数え直す。人数計が付けた最後の番号を、人数計で見て、一緒に残す。
  action recount(w: str): bool = {
    val s = { base: inside + waiting, from: if (w == "recountNoNumber") 0 else if (w == "recountReceived") medium.exits.fold(0, (m, n) => if (n > m) n else m) else left, entries: 0, exits: if (w == "recountNoNumber") Set() else medium.exits }
    all { not(half), medium' = s, device' = s, half' = half, inside' = inside, waiting' = waiting, left' = left }
  }
  action stutter = all { medium' = medium, device' = device, half' = half, inside' = inside, waiting' = waiting, left' = left }
  action plan(w: str): bool = {
    nondet n = 1.to(MOST).oneOf()
    any { admit(w), finishAdmit(w), pass, leave, counterArrives(w, n), replace(w), recount(w), stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")              // 手順を変えない。どの性質も通る
  action stepTwiceCounted = plan("twiceCounted")      // 同じ番号が二度届いたら、二人が出たと数える
  action stepRecountNoNumber = plan("recountNoNumber") // 数え直した時の、人数計の番号を残さない
  action stepRecountReceived = plan("recountReceived") // 数え直した時に、端末が受け取った最後の番号を残す
  action stepRecountNotCarried = plan("recountNotCarried") // 数え直した人数と、その後の入場の件数を、替わった端末へ引き継がない
  action stepSpareEmpty = plan("spareEmpty")          // 替わった端末が、媒体から何も読まずに始める
  action stepPassFirst = plan("passFirst")            // 媒体に書く前に、人を通す

  val neverCountedLow = inside + waiting <= headcount(medium)
  val withinCapacity = inside + waiting <= CAPACITY
}
