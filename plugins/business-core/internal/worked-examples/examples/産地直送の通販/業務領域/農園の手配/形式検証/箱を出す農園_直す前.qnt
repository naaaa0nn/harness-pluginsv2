// 一つの注文に、箱を出す農園が一つに決まるか（直す前）。
// 農園の数と捨てたものは「箱を出す農園.qnt」と同じである。決め方だけが違う二つの案を並べる。
//
//   quint run "箱を出す農園_直す前.qnt" --step=stepLateReplyAccepted --invariant=oneFarm
//     → 違反。期限を過ぎた返事も受けると、次に頼んだ農園と、二つの農園が箱を出しうる。
//   quint run "箱を出す農園_直す前.qnt" --step=stepGiveUpAtFirstRefusal --invariant=neverGivesUpEarly
//     → 違反。一軒が断っただけで、まだ頼んでいない農園を残して用意できないと決める。
//   quint run "箱を出す農園_直す前.qnt" --step=stepGiveUpAtFirstRefusal --invariant=oneFarm
//     → 違反なし。箱が余らないことだけを見ていると、早くあきらめることに気づけない。
module sourcingBefore {
  pure val FARMS: Set[int] = Set(1, 2, 3)

  var state: str
  var request: int -> str
  var boxes: Set[int]

  val alive = FARMS.filter(f => Set("waiting", "accepted").contains(request.get(f)))
  val unasked = FARMS.filter(f => request.get(f) == "new")

  action init = all { state' = "searching", request' = FARMS.mapBy(_ => "new"), boxes' = Set() }

  action ask(f: int): bool = all {
    state == "searching", alive == Set(), unasked.contains(f), unasked.forall(g => f <= g),
    request' = request.set(f, "waiting"), state' = state, boxes' = boxes,
  }
  action accept(f: int): bool = all { request' = request.set(f, "accepted"), state' = "ready", boxes' = boxes }
  action requestEnds(f: int): bool = all {
    request.get(f) == "waiting", request' = request.set(f, "ended"), state' = state, boxes' = boxes,
  }
  action ships(f: int): bool = all {
    request.get(f) == "accepted",
    boxes' = boxes.union(Set(f)), request' = request.set(f, "ended"), state' = "shipped",
  }

  // 案1：返事が来たら、期限を過ぎていても受ける。
  action acceptAnyTime(f: int): bool = all { Set("waiting", "ended").contains(request.get(f)), not(boxes.contains(f)), accept(f) }
  // 案2：一軒が断るか期限が過ぎたら、用意できないと決める。
  action acceptWaiting(f: int): bool = all { request.get(f) == "waiting", accept(f) }
  action giveUpAtOnce(f: int): bool = all {
    request.get(f) == "waiting", request' = request.set(f, "ended"), state' = "none", boxes' = boxes,
  }

  action step = stepLateReplyAccepted
  action stepLateReplyAccepted = { nondet f = FARMS.oneOf() any { ask(f), requestEnds(f), acceptAnyTime(f), ships(f) } }
  action stepGiveUpAtFirstRefusal = { nondet f = FARMS.oneOf() any { ask(f), giveUpAtOnce(f), acceptWaiting(f), ships(f) } }

  val oneFarm = alive.union(boxes).size() <= 1
  val neverGivesUpEarly = state == "none" implies unasked == Set()
}
