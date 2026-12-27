// 入場を止めると再開の重なり.qnt の決まりを、一つずつ変える。w が、変えた決まりの名前である。asAgreed は、今の決まりと同じに動く。
// 状態と性質の意味は、入場を止めると再開の重なり.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module stop_and_reopen_before {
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
  action stop(w: str, d: int): bool = all {
    danger.get(d) == "none", danger' = danger.set(d, "seen"), kept' = if (w == "secondNotKept" and stoppedByDanger) kept else kept.union(Set(d)),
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
  action reopen(w: str): bool = all {
    order != Set(), not(cancelled), reopened' = if (w == "reopenAll") kept else reopened.union(order), order' = Set(), danger' = danger, kept' = kept, told' = told, keepGate, keepLanes,
  }
  // 止めた係が、代表の決定を待たずに再開する。
  action reopenByGate(w: str): bool = all { w == "reopenByGate", stoppedByDanger, reopened' = kept, danger' = danger, kept' = kept, told' = told, order' = order, keepGate, keepLanes }
  action becomeFull = all { not(full), full' = true, cancelled' = cancelled, keepStops, keepLanes }
  // 数え直して、定員より少ない。人数で止めた分だけを終える。
  action recount(w: str): bool = all { full, full' = false, cancelled' = cancelled, reopened' = if (w == "recountReopens") kept else reopened, danger' = danger, kept' = kept, told' = told, order' = order, keepLanes }
  action hearCancel = all { not(cancelled), cancelled' = true, full' = full, keepStops, keepLanes }

  // 入場の、読む一歩。
  action readEntry(w: str, l: int): bool = all { not(lanes.get(l)), mayEnter or (w == "cancelIgnored" and not(stoppedByDanger) and not(full)), lanes' = lanes.set(l, true), intoDanger' = intoDanger, intoFull' = intoFull, afterCancel' = afterCancel, keepStops, keepGate }
  // 入場の、記録する一歩。記録する時の値で判定し直す。
  action record(w: str, l: int): bool = {
    val ok = w == "recordAsRead" or mayEnter or (w == "fullAsRead" and not(stoppedByDanger) and not(cancelled)) or (w == "cancelIgnored" and not(stoppedByDanger) and not(full))
    all {
      lanes.get(l), lanes' = lanes.set(l, false), keepStops, keepGate,
      intoDanger' = (intoDanger or (ok and DANGERS.exists(d => danger.get(d) == "seen"))),
      intoFull' = (intoFull or (ok and full)),
      afterCancel' = (afterCancel or (ok and cancelled)),
    }
  }
  action stutter = all { keepStops, keepGate, keepLanes }
  action plan(w: str): bool = {
    nondet d = DANGERS.oneOf()
    nondet l = LANES.oneOf()
    any { stop(w, d), tell(d), decide(d), reopen(w), reopenByGate(w), becomeFull, recount(w), hearCancel, readEntry(w, l), record(w, l), stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")              // 決まりを変えない。どの性質も通る
  action stepRecordAsRead = plan("recordAsRead")      // 入れてよいと読んだら、記録する時に確かめ直さない
  action stepFullAsRead = plan("fullAsRead")          // そのうち、人数で止めたことだけを確かめ直さない
  action stepSecondNotKept = plan("secondNotKept")    // もう止めている間に見た危険を、残さない
  action stepReopenAll = plan("reopenAll")            // 再開したら、決めていない危険の分まで、止めたことを終える
  action stepReopenByGate = plan("reopenByGate")      // 止めた係が、代表の決定を待たずに再開する
  action stepRecountReopens = plan("recountReopens")  // 数え直して空いていれば、危険で止めた分も再開する
  action stepCancelIgnored = plan("cancelIgnored")    // 中止を理由に止めても、危険と人数で止めていなければ入れる

  val neverIntoDanger = not(intoDanger)
  val stopsWhenFull = not(intoFull)
  val neverAfterCancel = not(afterCancel)
  val reopensAfterAll = (DANGERS.forall(d => danger.get(d) != "seen") and order == Set() and not(full) and not(cancelled)) implies mayEnter
}
