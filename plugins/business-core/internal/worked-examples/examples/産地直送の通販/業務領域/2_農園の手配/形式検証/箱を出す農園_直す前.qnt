// 一つの注文に、箱を出す農園が一つに決まり、早くあきらめないか（直す前）。
// 農園の数、性質と決まりの対応、捨てたものは「箱を出す農園.qnt」と同じである。決め方だけが違う五つの案を並べる。
// どの案も、正午に間に合わなくなる前だけを調べる。
//
//   quint run "箱を出す農園_直す前.qnt" --step=stepLateReplyAccepted --invariant=oneAliveRequest
//     → 違反。期限を過ぎた返事も受けると、次に頼んだ農園と、二つの農園が箱を出しうる（状態不変条件1）。
//   quint run "箱を出す農園_直す前.qnt" --step=stepLateReplyAccepted --invariant=endedRequestStays
//     → 違反。終わった依頼が生き返る（遷移制約）。
//   quint run "箱を出す農園_直す前.qnt" --step=stepAskTwoFarms --invariant=oneAliveRequest
//     → 違反。返事を待つ間に次の農園へ頼むと、有効な依頼が二つになる（状態不変条件1）。
//   quint run "箱を出す農園_直す前.qnt" --step=stepStopSourcingOnly --invariant=endedHasNoFarm
//     → 違反。手配だけを止めたにすると、引き受けた農園が箱を出しうる（状態不変条件2）。
//   quint run "箱を出す農園_直す前.qnt" --step=stepStopAnyTime --invariant=endedSourcingStays
//     → 違反。出荷した後の取りやめの求めで、出荷したから止めたへ移る（遷移制約）。
//   quint run "箱を出す農園_直す前.qnt" --step=stepGiveUpAtFirstRefusal --invariant=neverGivesUpEarly
//     → 違反。一軒が断っただけで、まだ頼んでいない農園を残して用意できないと決める（結果2）。
//   quint run "箱を出す農園_直す前.qnt" --step=stepGiveUpAtFirstRefusal --invariant=oneAliveRequest
//     → 違反なし。箱が余らないことだけを見ていると、早くあきらめることに気づけない。
module sourcingBefore {
  pure val FARMS: Set[int] = Set(1, 2, 3)

  var state: str
  var request: int -> str
  var boxes: Set[int]
  var results: Set[str]
  var everEnded: Set[int]

  val alive = FARMS.filter(f => Set("waiting", "accepted").contains(request.get(f)))
  val unasked = FARMS.filter(f => request.get(f) == "new")

  action init = all {
    state' = "searching", request' = FARMS.mapBy(_ => "new"), boxes' = Set(), results' = Set(), everEnded' = Set(),
  }
  action becomes(newState: str, newRequest: int -> str): bool = all {
    state' = newState, request' = newRequest,
    results' = if (Set("shipped", "none", "stopped").contains(newState)) results.union(Set(newState)) else results,
    everEnded' = everEnded.union(FARMS.filter(f => newRequest.get(f) == "ended")),
  }
  val allEnded = FARMS.mapBy(f => if (alive.contains(f)) "ended" else request.get(f))

  action ask(f: int): bool = all {
    state == "searching", alive == Set(), unasked.contains(f), unasked.forall(g => f <= g),
    becomes(state, request.set(f, "waiting")), boxes' = boxes,
  }
  action acceptWaiting(f: int): bool = all { request.get(f) == "waiting", becomes("ready", request.set(f, "accepted")), boxes' = boxes }
  action requestEnds(f: int): bool = all { request.get(f) == "waiting", becomes(state, request.set(f, "ended")), boxes' = boxes }
  action ships(f: int): bool = all {
    request.get(f) == "accepted", becomes("shipped", request.set(f, "ended")), boxes' = boxes.union(Set(f)),
  }

  // 案1：返事が来たら、期限を過ぎていても受ける。
  action acceptAnyTime(f: int): bool = all {
    Set("waiting", "ended").contains(request.get(f)), not(boxes.contains(f)), becomes("ready", request.set(f, "accepted")), boxes' = boxes,
  }
  // 案2：一軒が断るか期限が過ぎたら、用意できないと決める。
  action giveUpAtOnce(f: int): bool = all { request.get(f) == "waiting", becomes("none", request.set(f, "ended")), boxes' = boxes }
  // 案3：手配だけを止めたにし、依頼を終えない。
  action stopSourcingOnly = all { state == "searching" or state == "ready", becomes("stopped", request), boxes' = boxes }
  // 案4：取りやめの求めが来たら、箱が出た後でも止めたにする。
  action stopAnyTime = all { state != "stopped", becomes("stopped", allEnded), boxes' = boxes }
  // 案5：返事を待つ間に、次の農園へも頼む。
  action askWhileWaiting(f: int): bool = all {
    state == "searching", unasked.contains(f), unasked.forall(g => f <= g), becomes(state, request.set(f, "waiting")), boxes' = boxes,
  }

  action step = stepLateReplyAccepted
  action stepLateReplyAccepted = { nondet f = FARMS.oneOf() any { ask(f), requestEnds(f), acceptAnyTime(f), ships(f) } }
  action stepGiveUpAtFirstRefusal = { nondet f = FARMS.oneOf() any { ask(f), giveUpAtOnce(f), acceptWaiting(f), ships(f) } }
  action stepStopSourcingOnly = { nondet f = FARMS.oneOf() any { ask(f), requestEnds(f), acceptWaiting(f), stopSourcingOnly } }
  action stepAskTwoFarms = { nondet f = FARMS.oneOf() any { askWhileWaiting(f), requestEnds(f), acceptWaiting(f), ships(f) } }
  action stepStopAnyTime = { nondet f = FARMS.oneOf() any { ask(f), requestEnds(f), acceptWaiting(f), ships(f), stopAnyTime } }

  val oneAliveRequest = alive.size() <= 1 and alive.union(boxes).size() <= 1
  val endedHasNoFarm = and {
    results != Set() implies alive == Set(),
    (state == "none" or state == "stopped") implies boxes == Set(),
  }
  val endedSourcingStays = results.size() <= 1 and results.forall(r => r == state)
  val endedRequestStays = everEnded.forall(f => request.get(f) == "ended")
  val neverGivesUpEarly = state == "none" implies unasked == Set()
}
