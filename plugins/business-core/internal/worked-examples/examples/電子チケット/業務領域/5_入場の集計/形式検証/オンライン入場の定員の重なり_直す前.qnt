// オンライン入場の定員の重なり.qnt の決まりを、一つずつ変える。w が、変えた決まりの名前である。asAgreed は、今の決まりと同じに動く。
// 状態と性質の意味は、オンライン入場の定員の重なり.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module online_capacity_before {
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
  // 記録する一歩。
  action answer(w: str, q: int): bool = {
    val h = asks.get(q).who
    val room =
      if (w == "roomAsRead") asks.get(q).room
      else if (w == "passedOnly") HOLDERS.filter(x => place.get(x) == "in").size() + leftUncounted < CAPACITY
      else if (w == "capacityExceeded") count <= CAPACITY
      else if (w == "fullEarly") count + 1 < CAPACITY
      else count < CAPACITY
    val ok = (w == "roomUnchecked" or room) and used.get(h) < ISSUED and place.get(h) == "out"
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
  action plan(w: str): bool = {
    nondet q = PAIR.oneOf()
    nondet h = HOLDERS.oneOf()
    any { readAsk(q, h), answer(w, q), pass(h), leave(h), counterArrives, stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")              // 決まりを変えない。どの性質も通る
  action stepRoomAsRead = plan("roomAsRead")          // 中の人数を、記録する時に確かめ直さない
  action stepPassedOnly = plan("passedOnly")          // 記録して、まだ通っていない人を数えない
  action stepCapacityExceeded = plan("capacityExceeded") // ちょうど定員の時にも、もう一人入れる
  action stepFullEarly = plan("fullEarly")            // 定員まで一人空いていても、断る

  val withinCapacity = people <= CAPACITY
  val usedWithinIssued = HOLDERS.forall(h => used.get(h) <= ISSUED)
  val refusedOnlyWhenNoRoom = not(needless)
}
