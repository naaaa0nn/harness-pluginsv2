// 危険を見て止めることと、代表が再開を決めることと、入場の記録が重なっても、危険が残っている入口へ人を入れないか。
// 決まり：入場と退場の業務知識の「入場を止める」「止めた入場を再開する」「中の人数を数え直す」、入場と退場の永続化の「入場を止めていないこと」。
//
//   neverIntoDanger      だれかが見て、代表がまだ無くなったと決めていない危険がある間は、入場を記録しない
//   stopsWhenFull        中の人数が合わないか、定員に達して止めた間は、入場を記録しない
//   neverAfterCancel     中止を理由に止めた後は、入場を記録しない
//   reopensAfterAll      すべての危険について再開し、人数でも中止でも止めていなければ、また入れられる
//
// 代表が知るのは、係が残した危険だけで、人が伝える間は遅れる。代表が「無くなった」と決めた危険は、本当に無くなったとする。
// 危険は三つまで、同時に進む入場の判定は二つまでである。
//
//   quint verify "入場を止めると再開の重なり.qnt" --backend=tlc --invariants neverIntoDanger stopsWhenFull neverAfterCancel reopensAfterAll → 違反なし
//   quint test "入場を止めると再開の重なり.qnt"
module stop_and_reopen {
  pure val DANGERS: Set[int] = Set(1, 2, 3)
  pure val LANES: Set[int] = Set(1, 2)
  // 危険ごとの段階。none（まだ無い）、seen（係が見た）、cleared（代表が無くなったと決めた）。
  var danger: int -> str
  var kept: Set[int]        // 入口の端末に残した、止めた理由の危険
  var reopened: Set[int]    // そのうち、再開を記録したもの
  var told: Set[int]        // 代表に伝わった危険
  var order: Set[int]       // 代表が決めて、窓口係に伝わる途中の、再開してよい危険
  var full: bool            // 人数が合わないか、定員に達して止めている
  var cancelled: bool       // その日の中止を理由に止めた
  var lanes: int -> bool    // 入れてよいと読み終え、記録を待っている
  var intoDanger: bool      // 危険が残る間に、入場を記録した（検査のためだけに持つ）
  var intoFull: bool        // 人数で止めた間に、入場を記録した（検査のためだけに持つ）
  var afterCancel: bool     // 中止を理由に止めた後に、入場を記録した（検査のためだけに持つ）

  action init = all {
    danger' = DANGERS.mapBy(_ => "none"), kept' = Set(), reopened' = Set(), told' = Set(), order' = Set(), full' = false, cancelled' = false,
    lanes' = LANES.mapBy(_ => false), intoDanger' = false, intoFull' = false, afterCancel' = false,
  }
  action keepStops = all { danger' = danger, kept' = kept, reopened' = reopened, told' = told, order' = order }
  action keepGate = all { full' = full, cancelled' = cancelled }
  action keepLanes = all { lanes' = lanes, intoDanger' = intoDanger, intoFull' = intoFull, afterCancel' = afterCancel }

  val stoppedByDanger = kept.exclude(reopened) != Set()
  val mayEnter = not(stoppedByDanger) and not(full) and not(cancelled)

  // 係が危険を見て、止める。もう止めていても、見た危険を残す。
  action stop(d: int): bool = all {
    danger.get(d) == "none", danger' = danger.set(d, "seen"), kept' = kept.union(Set(d)),
    reopened' = reopened, told' = told, order' = order, keepGate, keepLanes,
  }
  // 人が、代表に知らせる。
  action tell(d: int): bool = all {
    kept.contains(d), not(told.contains(d)), told' = told.union(Set(d)), danger' = danger, kept' = kept, reopened' = reopened, order' = order, keepGate, keepLanes,
  }
  // 代表が、知らされた危険の一つについて、無くなったと決める。
  action decide(d: int): bool = all {
    told.contains(d), danger.get(d) == "seen", danger' = danger.set(d, "cleared"), order' = order.union(Set(d)),
    kept' = kept, reopened' = reopened, told' = told, keepGate, keepLanes,
  }
  // 決定を伝えられた窓口係が、端末で再開する。代表が決めた危険についてだけ、再開を残す。
  action reopen = all {
    order != Set(), not(cancelled), reopened' = reopened.union(order), order' = Set(), danger' = danger, kept' = kept, told' = told, keepGate, keepLanes,
  }
  action becomeFull = all { not(full), full' = true, cancelled' = cancelled, keepStops, keepLanes }
  // 数え直して、定員より少ない。人数で止めた分だけを終える。
  action recount = all { full, full' = false, cancelled' = cancelled, keepStops, keepLanes }
  action hearCancel = all { not(cancelled), cancelled' = true, full' = full, keepStops, keepLanes }

  // 入場の、読む一歩。
  action readEntry(l: int): bool = all { not(lanes.get(l)), mayEnter, lanes' = lanes.set(l, true), intoDanger' = intoDanger, intoFull' = intoFull, afterCancel' = afterCancel, keepStops, keepGate }
  // 入場の、記録する一歩。記録する時の値で判定し直す。
  action record(l: int): bool = {
    val ok = mayEnter
    all {
      lanes.get(l), lanes' = lanes.set(l, false), keepStops, keepGate,
      intoDanger' = (intoDanger or (ok and DANGERS.exists(d => danger.get(d) == "seen"))),
      intoFull' = (intoFull or (ok and full)),
      afterCancel' = (afterCancel or (ok and cancelled)),
    }
  }
  action stutter = all { keepStops, keepGate, keepLanes }
  action step = {
    nondet d = DANGERS.oneOf()
    nondet l = LANES.oneOf()
    any { stop(d), tell(d), decide(d), reopen, becomeFull, recount, hearCancel, readEntry(l), record(l), stutter }
  }

  val neverIntoDanger = not(intoDanger)
  val stopsWhenFull = not(intoFull)
  val neverAfterCancel = not(afterCancel)
  val reopensAfterAll = (DANGERS.forall(d => danger.get(d) != "seen") and order == Set() and not(full) and not(cancelled)) implies mayEnter

  // 正常に終わった例：雷を見て止め、代表が決めて再開し、また人が入る。
  run stopAndReopenTest = init.then(stop(1)).then(tell(1)).then(decide(1)).then(reopen).then(readEntry(1)).then(record(1)).expect(mayEnter and not(intoDanger))
  // 場面に届いた例：入れてよいと読んだ後に、係が止める。
  run stoppedMeanwhileTest = init.then(readEntry(1)).then(stop(1)).then(record(1)).expect(not(intoDanger) and not(mayEnter))
  // 場面に届いた例：雷で止めている間に、押し合いを見る。雷についての再開が届いても、まだ入れない。
  run secondDangerTest = init.then(stop(1)).then(tell(1)).then(decide(1)).then(stop(2)).then(reopen).expect(not(mayEnter)).then(tell(2)).then(decide(2)).then(reopen).expect(mayEnter)
  // 場面に届いた例：危険と人数の、両方で止めている。数え直しても、危険の分は止めたままである。
  run bothReasonsTest = init.then(becomeFull).then(stop(1)).then(recount).expect(not(mayEnter))
  // 場面に届いた例：再開が決まった後に、中止を理由に止める。
  run cancelledBeforeReopenTest = init.then(stop(1)).then(tell(1)).then(decide(1)).then(hearCancel).then(reopen).fail()
}
