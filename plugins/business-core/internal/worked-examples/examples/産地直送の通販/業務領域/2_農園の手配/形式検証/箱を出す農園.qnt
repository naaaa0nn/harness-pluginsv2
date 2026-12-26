// 一つの注文に、箱を出す農園が一つに決まり、早くあきらめないか（直した後）。
//
// 確かめる決まり（農園の手配の業務知識）と、性質の名前：
//   状態不変条件1「有効な依頼は、一つの手配に多くても一つ」           oneAliveRequest
//   状態不変条件2「終わった手配に、有効な依頼は無い」                 endedHasNoFarm
//   遷移制約「出荷した、用意できない、止めたからは、どこへも移らない」   endedSourcingStays
//   遷移制約「終わった依頼も、生き返らない」                             endedRequestStays
//   導出「次に頼む農園」と結果2「頼める農園が残っているうちは、用意できないと決めない」   neverGivesUpEarly
// 判定が重なることは「返事と期限と取りやめが重なったとき.qnt」で調べる。ここでは一件ずつ確定する。
//
// 捨てたもの：品、箱の数、時刻の長さ。返事の期限は、返事を待つ間のいつでも来うるものとして置く。
// late は、これから頼んでも返事の期限が前日の正午より後になる時期に入ったことを示す。正午は、その後のいつでも来うる。
// 遅れた返事は、依頼が終わった後にも届く。箱が出たことと、その知らせを受けることは、一歩にまとめた。
//
//   quint verify "箱を出す農園.qnt" --backend=tlc --invariants oneAliveRequest endedHasNoFarm endedSourcingStays endedRequestStays neverGivesUpEarly   → 違反なし
//   quint test "箱を出す農園.qnt"   → 前件に届く例
module sourcing {
  pure val FARMS: Set[int] = Set(1, 2, 3)   // 頼む順

  var state: str              // "searching"、"ready"、"shipped"、"none"、"stopped"
  var request: int -> str     // "new"、"waiting"、"accepted"、"ended"
  var boxes: Set[int]         // 箱を出した農園
  var late: bool              // これから頼んでも、返事が前日の正午に間に合わない
  var results: Set[str]       // 手配が終わった時の状態の控え
  var everEnded: Set[int]     // 依頼が一度でも終わった農園

  val alive = FARMS.filter(f => Set("waiting", "accepted").contains(request.get(f)))
  val unasked = FARMS.filter(f => request.get(f) == "new")

  action init = all {
    state' = "searching", request' = FARMS.mapBy(_ => "new"), boxes' = Set(), late' = false, results' = Set(), everEnded' = Set(),
  }
  // 手配と依頼を一緒に確定し、控えを足す。
  action becomes(newState: str, newRequest: int -> str): bool = all {
    state' = newState, request' = newRequest, late' = late,
    results' = if (Set("shipped", "none", "stopped").contains(newState)) results.union(Set(newState)) else results,
    everEnded' = everEnded.union(FARMS.filter(f => newRequest.get(f) == "ended")),
  }
  val allEnded = FARMS.mapBy(f => if (alive.contains(f)) "ended" else request.get(f))

  action ask(f: int): bool = all {
    state == "searching", alive == Set(), not(late), unasked.contains(f), unasked.forall(g => f <= g),
    becomes(state, request.set(f, "waiting")), boxes' = boxes,
  }
  action giveUp = all { state == "searching", alive == Set(), unasked == Set() or late, becomes("none", request), boxes' = boxes }
  // 前日の正午に、箱が出ていない。
  action noonComes = all { late, state == "searching" or state == "ready", becomes("none", allEnded), boxes' = boxes }
  // 引き受けは、依頼が返事待ちのときだけ受ける。終わった依頼への返事は、何も変えない。
  action farmAccepts(f: int): bool = all { request.get(f) == "waiting", becomes("ready", request.set(f, "accepted")), boxes' = boxes }
  action lateReply(f: int): bool = all { request.get(f) == "ended", becomes(state, request), boxes' = boxes }
  // 断る、期限が過ぎる。どちらも依頼が終わる。
  action requestEnds(f: int): bool = all { request.get(f) == "waiting", becomes(state, request.set(f, "ended")), boxes' = boxes }
  action farmWithdraws(f: int): bool = all {
    request.get(f) == "accepted", state == "ready", becomes("searching", request.set(f, "ended")), boxes' = boxes,
  }
  action ships(f: int): bool = all {
    request.get(f) == "accepted", state == "ready", becomes("shipped", request.set(f, "ended")), boxes' = boxes.union(Set(f)),
  }
  // 農園に電話で確かめるので、箱が出ていれば止まらない。
  action stop = all { state == "searching" or state == "ready", becomes("stopped", allEnded), boxes' = boxes }
  action timePasses = all {
    late' = true, state' = state, request' = request, boxes' = boxes, results' = results, everEnded' = everEnded,
  }
  action stutter = all { becomes(state, request), boxes' = boxes }

  action step = {
    nondet f = FARMS.oneOf()
    any {
      ask(f), giveUp, noonComes, farmAccepts(f), lateReply(f), requestEnds(f), farmWithdraws(f), ships(f), stop, timePasses, stutter,
    }
  }

  val oneAliveRequest = alive.size() <= 1 and alive.union(boxes).size() <= 1
  val endedHasNoFarm = and {
    results != Set() implies alive == Set(),
    (state == "none" or state == "stopped") implies boxes == Set(),
  }
  val endedSourcingStays = results.size() <= 1 and results.forall(r => r == state)
  val endedRequestStays = everEnded.forall(f => request.get(f) == "ended")
  val neverGivesUpEarly = state == "none" implies (unasked == Set() or late)

  // 前件に届く例
  // 一軒目の期限が過ぎ、二軒目が引き受けた後に、一軒目の返事が来る。
  run lateReplyIsIgnoredTest =
    init.then(ask(1)).then(requestEnds(1)).then(ask(2)).then(farmAccepts(2)).then(lateReply(1)).then(ships(2))
      .expect(boxes == Set(2))
  // 引き受けた農園が辞退し、次の農園が箱を出す。
  run substituteShipsTest =
    init.then(ask(1)).then(farmAccepts(1)).then(farmWithdraws(1)).then(ask(2)).then(farmAccepts(2)).then(ships(2))
      .expect(boxes == Set(2) and state == "shipped")
  // 三軒とも尽きて、用意できないと決まる。
  run allFarmsEndTest =
    init.then(ask(1)).then(requestEnds(1)).then(ask(2)).then(requestEnds(2)).then(ask(3)).then(farmAccepts(3))
      .then(farmWithdraws(3)).then(giveUp).expect(state == "none")
  // 引き受けた農園の箱が出ないまま正午になり、手配と依頼が一緒に終わる。
  run noonEndsBothTest =
    init.then(ask(1)).then(farmAccepts(1)).then(timePasses).then(noonComes).expect(state == "none" and alive == Set())
  // 引き受けた農園があるときに止めると、手配と依頼が一緒に終わる。
  run stopEndsBothTest =
    init.then(ask(1)).then(farmAccepts(1)).then(stop).expect(state == "stopped" and request.get(1) == "ended")
  // 箱が出た後に取りやめの求めが届いても、止めたにならない。
  run stopAfterShippedTest = init.then(ask(1)).then(farmAccepts(1)).then(ships(1)).then(stop).fail()
}
