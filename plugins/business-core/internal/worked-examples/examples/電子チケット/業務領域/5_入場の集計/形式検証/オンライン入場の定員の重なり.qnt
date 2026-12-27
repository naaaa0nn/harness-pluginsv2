// 人が倒れる危険のあるエリアで、オンライン入場の入口が二つ以上あり、同時に尋ねられても、中の人数が定員を超えないか。
// 決まり：入場の集計の業務知識の「残りを答えて入れる」、入場と退場の業務知識の「中の人数」。
// 中の人数は、本部が、記録した入場から、出口の人数計が数えた人数を引いて求める。人数計の知らせは、遅れることも、届かないこともある。
//
//   withinCapacity        中にいる人と、記録してこれから通る人の合計が、定員を超えない
//   usedWithinIssued      使い終えた回数が、発行した回数を超えない
//   refusedOnlyWhenNoRoom 断るのは、中の人数が定員に達しているか、残りが無いか、本人が中にいる時だけである
//
// 定員は2人、持ち主は三人で、どの人の権利も2回である。同時の尋ねは二つまで、記録は6件までである。だれがどの入口で尋ねるかは、判定に使わないので写さない。
// 先の入場を別の人だったと決めて入れることは写さない。その時も、中の人数は同じように判定する。
//
//   quint verify "オンライン入場の定員の重なり.qnt" --backend=tlc --invariants withinCapacity usedWithinIssued refusedOnlyWhenNoRoom → 違反なし
//   quint test "オンライン入場の定員の重なり.qnt"
module online_capacity {
  pure val CAPACITY: int = 2
  pure val HOLDERS: Set[str] = Set("a", "b", "c")
  pure val PAIR: Set[int] = Set(1, 2)
  pure val ISSUED: int = 2
  type Ask = { who: str, room: bool }
  pure val NO_ASK: Ask = { who: "", room: false }

  var used: str -> int          // 使い終えた回数
  var place: str -> str         // 本人のいる所。out、waiting（記録して、まだ通っていない）、in
  var leftUncounted: int        // 出たが、人数計の知らせがまだ本部に届いていない人数
  var asks: int -> Ask          // 読み終えて、まだ答えていない尋ね
  var needless: bool            // 入れられるのに断った（検査のためだけに持つ）

  action init = all { used' = HOLDERS.mapBy(_ => 0), place' = HOLDERS.mapBy(_ => "out"), leftUncounted' = 0, asks' = PAIR.mapBy(_ => NO_ASK), needless' = false }
  val people = HOLDERS.filter(h => place.get(h) != "out").size()   // 本当の人数
  val count = people + leftUncounted                               // 本部が求める、中の人数
  def mayEnter(h: str): bool = used.get(h) < ISSUED and place.get(h) == "out" and count < CAPACITY

  action readAsk(q: int, h: str): bool = all {
    asks.get(q) == NO_ASK, asks' = asks.set(q, { who: h, room: count < CAPACITY }), used' = used, place' = place, leftUncounted' = leftUncounted, needless' = needless,
  }
  // 記録する一歩。中の人数、残り、本人が中にいないことを、記録する時の値で判定し直す。
  action answer(q: int): bool = {
    val h = asks.get(q).who
    val ok = mayEnter(h)
    all {
      asks.get(q) != NO_ASK, asks' = asks.set(q, NO_ASK), leftUncounted' = leftUncounted,
      used' = if (ok) used.setBy(h, n => n + 1) else used, place' = if (ok) place.set(h, "waiting") else place,
      needless' = (needless or (not(ok) and mayEnter(h))),
    }
  }
  action pass(h: str): bool = all { place.get(h) == "waiting", place' = place.set(h, "in"), used' = used, leftUncounted' = leftUncounted, asks' = asks, needless' = needless }
  // 出る。人数計の知らせは、後から届く。
  action leave(h: str): bool = all { place.get(h) == "in", place' = place.set(h, "out"), leftUncounted' = leftUncounted + 1, used' = used, asks' = asks, needless' = needless }
  action counterArrives = all { leftUncounted > 0, leftUncounted' = leftUncounted - 1, place' = place, used' = used, asks' = asks, needless' = needless }
  action stutter = all { used' = used, place' = place, leftUncounted' = leftUncounted, asks' = asks, needless' = needless }
  action step = {
    nondet q = PAIR.oneOf()
    nondet h = HOLDERS.oneOf()
    any { readAsk(q, h), answer(q), pass(h), leave(h), counterArrives, stutter }
  }

  val withinCapacity = people <= CAPACITY
  val usedWithinIssued = HOLDERS.forall(h => used.get(h) <= ISSUED)
  val refusedOnlyWhenNoRoom = not(needless)

  action enter(q: int, h: str): bool = readAsk(q, h).then(answer(q)).then(pass(h))
  // 正常に終わった例：二人で定員に達する。一人が出て、知らせが届くと、次の人が入る。
  run nextAfterLeaveTest = init.then(enter(1, "a")).then(enter(1, "b")).then(leave("a")).then(readAsk(1, "c")).then(answer(1)).expect(place.get("c") == "out").then(counterArrives).then(enter(1, "c")).expect(people == 2)
  // 場面に届いた例：残り一人ぶんを、二つの入口が同時に尋ねる。入れるのは、先に記録した一人だけである。
  run lastPlaceTogetherTest = init.then(enter(1, "a")).then(readAsk(1, "b")).then(readAsk(2, "c")).then(answer(1)).then(answer(2)).expect(people == 2 and place.get("c") == "out")
}
