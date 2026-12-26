// 一つの注文に、箱を出す農園が一つに決まるか（直した後）。
// 確かめる決まり：農園の手配の業務知識「農園に頼む」「農園の返事を受ける」「農園の辞退を受ける」「手配を止める」。
//
// 捨てたもの：品、箱の数、時刻の長さ。返事の期限は、返事を待つ間のいつでも来うるものとして置く。
// 農園は、札を持てばいつでも箱を出しうる。遅れた返事は、依頼が終わった後にも届く。
//
//   oneFarm          生きている依頼と、箱を出した農園を合わせて、多くても一つ
//   neverGivesUpEarly 用意できないと決めたとき、まだ頼んでいない農園が無い
//
//   quint verify "箱を出す農園.qnt" --backend=tlc --invariants oneFarm neverGivesUpEarly   → 違反なし
//   quint test "箱を出す農園.qnt"                                                      → 前件に届く例
module sourcing {
  pure val FARMS: Set[int] = Set(1, 2, 3)   // 頼む順

  var state: str              // "searching"、"ready"、"shipped"、"none"、"stopped"
  var request: int -> str     // "new"、"waiting"、"accepted"、"ended"
  var boxes: Set[int]         // 箱を出した農園

  val alive = FARMS.filter(f => Set("waiting", "accepted").contains(request.get(f)))
  val unasked = FARMS.filter(f => request.get(f) == "new")

  action init = all { state' = "searching", request' = FARMS.mapBy(_ => "new"), boxes' = Set() }

  action ask(f: int): bool = all {
    state == "searching", alive == Set(), unasked.contains(f), unasked.forall(g => f <= g),
    request' = request.set(f, "waiting"), state' = state, boxes' = boxes,
  }
  action giveUp = all {
    state == "searching", alive == Set(), unasked == Set(),
    state' = "none", request' = request, boxes' = boxes,
  }
  // 引き受けは、依頼が返事待ちのときだけ受ける。終わった依頼への返事は、何も変えない。
  action farmAccepts(f: int): bool = all {
    request.get(f) == "waiting",
    request' = request.set(f, "accepted"), state' = "ready", boxes' = boxes,
  }
  action lateReply(f: int): bool = all { request.get(f) == "ended", request' = request, state' = state, boxes' = boxes }
  // 断る、期限が過ぎる。どちらも依頼が終わる。
  action requestEnds(f: int): bool = all {
    request.get(f) == "waiting", request' = request.set(f, "ended"), state' = state, boxes' = boxes,
  }
  action farmWithdraws(f: int): bool = all {
    request.get(f) == "accepted", state == "ready",
    request' = request.set(f, "ended"), state' = "searching", boxes' = boxes,
  }
  action ships(f: int): bool = all {
    request.get(f) == "accepted", state == "ready",
    boxes' = boxes.union(Set(f)), request' = request.set(f, "ended"), state' = "shipped",
  }
  // 農園に電話で確かめるので、箱が出ていれば止まらない。
  action stop = all {
    state == "searching" or state == "ready",
    state' = "stopped", request' = FARMS.mapBy(f => if (alive.contains(f)) "ended" else request.get(f)), boxes' = boxes,
  }
  action stutter = all { state' = state, request' = request, boxes' = boxes }

  action step = {
    nondet f = FARMS.oneOf()
    any { ask(f), giveUp, farmAccepts(f), lateReply(f), requestEnds(f), farmWithdraws(f), ships(f), stop, stutter }
  }

  val oneFarm = alive.union(boxes).size() <= 1
  val neverGivesUpEarly = state == "none" implies unasked == Set()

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
}
