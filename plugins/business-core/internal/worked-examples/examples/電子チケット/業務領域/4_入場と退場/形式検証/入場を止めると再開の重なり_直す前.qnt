// 入場を止めると再開の重なり.qnt の決まりを、一つずつ変える。w が、変えた決まりの名前である。asAgreed は、今の決まりと同じに動く。
// 状態と性質の意味は、入場を止めると再開の重なり.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module stop_and_reopen_before {
  pure val DANGERS: Set[int] = Set(1, 2, 3)
  pure val LANES: Set[int] = Set(1, 2)
  // 危険ごとの段階。none（まだ無い）、seen（係が見た）、cleared（代表が無くなったと決めた）。
  var danger: int -> str
  var kept: Set[int]        // 理由を選んだ停止。見た危険で表す
  var blank: Set[int]       // 理由をまだ選んでいない停止。押した時に見た危険で表す。端末は、その危険を知らない
  var became: int -> int    // 理由をまだ選んでいなかった停止に、後から選んだ危険。0 は、選んでいない
  var reopened: Set[int]    // 理由を選んだ停止のうち、再開を記録したもの
  var told: Set[int]        // 代表に伝わった、理由を選んだ停止
  var toldBlank: Set[int]   // 代表に、理由が無いまま伝わった停止
  var order: Set[int]       // 代表が決めて、窓口係に伝わる途中の、再開してよい停止
  var orderBlank: Set[int]  // そのうち、理由が無いまま決めたもの
  var settled: Set[int]     // いまの理由について、代表が決めた停止（検査のためだけに持つ）
  var full: bool            // 人数が合わないか、定員に達して止めている
  var cancelled: bool       // その日の中止を理由に止めた
  var lanes: int -> bool    // 入れてよいと読み終え、記録を待っている
  var intoDanger: bool      // 危険が残る間に、入場を記録した（検査のためだけに持つ）
  var intoFull: bool        // 人数で止めた間に、入場を記録した（検査のためだけに持つ）
  var afterCancel: bool     // 中止を理由に止めた後に、入場を記録した（検査のためだけに持つ）

  action init = all {
    danger' = DANGERS.mapBy(_ => "none"), kept' = Set(), blank' = Set(), became' = DANGERS.mapBy(_ => 0), reopened' = Set(), told' = Set(), toldBlank' = Set(),
    order' = Set(), orderBlank' = Set(), settled' = Set(), full' = false, cancelled' = false,
    lanes' = LANES.mapBy(_ => false), intoDanger' = false, intoFull' = false, afterCancel' = false,
  }
  action keepRows = all { kept' = kept, blank' = blank, became' = became, reopened' = reopened }
  action keepTold = all { told' = told, toldBlank' = toldBlank }
  action keepOrder = all { order' = order, orderBlank' = orderBlank, settled' = settled }
  action keepStops = all { danger' = danger, keepRows, keepTold, keepOrder }
  action keepGate = all { full' = full, cancelled' = cancelled }
  action keepLanes = all { lanes' = lanes, intoDanger' = intoDanger, intoFull' = intoFull, afterCancel' = afterCancel }

  val stoppedByDanger = kept.exclude(reopened) != Set() or blank != Set()
  val mayEnter = not(stoppedByDanger) and not(full) and not(cancelled)
  // 決まりを変えた時に、入れてよいと読む条件
  def readsOk(w: str): bool = mayEnter or and {
    w == "cancelIgnored" or not(cancelled), not(full), if (w == "stopsOnReason") kept.exclude(reopened) == Set() else not(stoppedByDanger),
  }

  // 係が危険を見て、「入場を止める」を押す。理由は、まだ選んでいない。
  action press(d: int): bool = all {
    danger.get(d) == "none", not(stoppedByDanger), danger' = danger.set(d, "seen"), blank' = Set(d),
    kept' = kept, became' = became, reopened' = reopened, keepTold, keepOrder, keepGate, keepLanes,
  }
  // 押した時に見た危険を、理由に選ぶ。
  action name(d: int): bool = all {
    blank.contains(d), blank' = Set(), kept' = kept.union(Set(d)), became' = became.set(d, d), settled' = settled.exclude(Set(d)),
    danger' = danger, reopened' = reopened, keepTold, order' = order, orderBlank' = orderBlank, keepGate, keepLanes,
  }
  // 押した時の危険が無くなった後に、別の危険を見て、それだけを理由に選ぶ。
  action nameOther(e: int, d: int): bool = all {
    blank.contains(e), danger.get(e) == "cleared", danger.get(d) == "none", danger' = danger.set(d, "seen"),
    blank' = Set(), kept' = kept.union(Set(d)), became' = became.set(e, d), reopened' = reopened, keepTold, keepOrder, keepGate, keepLanes,
  }
  // 別の危険を見て、理由に足す。理由をまだ選んでいなければ、押した時の危険も一緒に選ぶ。
  action add(w: str, d: int): bool = all {
    danger.get(d) == "none", danger' = danger.set(d, "seen"),
    kept' = if (w == "secondNotKept" and stoppedByDanger) kept.union(blank) else kept.union(blank).union(Set(d)), blank' = Set(),
    became' = DANGERS.mapBy(e => if (blank.contains(e)) e else became.get(e)), settled' = settled.exclude(blank),
    reopened' = reopened, keepTold, order' = order, orderBlank' = orderBlank, keepGate, keepLanes,
  }
  // 人が、代表に知らせる。
  action tell(d: int): bool = all {
    or { kept.contains(d) and not(told.contains(d)), blank.contains(d) and not(toldBlank.contains(d)) },
    told' = if (kept.contains(d)) told.union(Set(d)) else told, toldBlank' = if (blank.contains(d)) toldBlank.union(Set(d)) else toldBlank,
    danger' = danger, keepRows, keepOrder, keepGate, keepLanes,
  }
  // 代表が、理由と一緒に知らされた停止の一つについて、危険が無くなったと決める。
  action decide(d: int): bool = all {
    told.contains(d), not(settled.contains(d)), danger' = danger.set(d, "cleared"), order' = order.union(Set(d)), settled' = settled.union(Set(d)),
    keepRows, keepTold, orderBlank' = orderBlank, keepGate, keepLanes,
  }
  // 代表が、理由の無いまま知らされた停止について、危険が無くなったと決める。その間に、係が理由を選んでいることがある。
  action decideBlank(d: int): bool = all {
    toldBlank.contains(d), danger.get(d) == "seen", danger' = danger.set(d, "cleared"), orderBlank' = orderBlank.union(Set(d)),
    settled' = if (blank.contains(d)) settled.union(Set(d)) else settled, keepRows, keepTold, order' = order, keepGate, keepLanes,
  }
  // 代表の決定を、端末に入れて再開する。
  action reopen(w: str): bool = all {
    order.union(orderBlank) != Set(), not(cancelled),
    reopened' = if (w == "reopenAll") kept else if (w == "blankClosesNamed") reopened.union(order).union(orderBlank.map(e => became.get(e)).intersect(kept)) else reopened.union(order),
    blank' = if (w == "reopenAll") Set() else blank.exclude(orderBlank),
    order' = Set(), orderBlank' = Set(), settled' = settled, danger' = danger, kept' = kept, became' = became, keepTold, keepGate, keepLanes,
  }
  // 止めた係が、代表の決定を待たずに再開する。
  action reopenByGate(w: str): bool = all { w == "reopenByGate", stoppedByDanger, reopened' = kept, blank' = Set(), danger' = danger, kept' = kept, became' = became, keepTold, keepOrder, keepGate, keepLanes }
  action becomeFull = all { not(full), full' = true, cancelled' = cancelled, keepStops, keepLanes }
  // 数え直して、定員より少ない。人数で止めた分だけを終える。
  action recount(w: str): bool = all {
    full, full' = false, cancelled' = cancelled, reopened' = if (w == "recountReopens") kept else reopened, blank' = if (w == "recountReopens") Set() else blank,
    danger' = danger, kept' = kept, became' = became, keepTold, keepOrder, keepLanes,
  }
  action hearCancel = all { not(cancelled), cancelled' = true, full' = full, keepStops, keepLanes }

  // 入場の、読む一歩。
  action readEntry(w: str, l: int): bool = all { not(lanes.get(l)), readsOk(w), lanes' = lanes.set(l, true), intoDanger' = intoDanger, intoFull' = intoFull, afterCancel' = afterCancel, keepStops, keepGate }
  // 入場の、記録する一歩。記録する時の値で判定し直す。
  action record(w: str, l: int): bool = {
    val ok = w == "recordAsRead" or readsOk(w) or (w == "fullAsRead" and not(stoppedByDanger) and not(cancelled))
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
    nondet e = DANGERS.oneOf()
    nondet l = LANES.oneOf()
    any { press(d), name(d), nameOther(e, d), add(w, d), tell(d), decide(d), decideBlank(d), reopen(w), reopenByGate(w), becomeFull, recount(w), hearCancel, readEntry(w, l), record(w, l), stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")              // 決まりを変えない。どの性質も通る
  action stepRecordAsRead = plan("recordAsRead")      // 入れてよいと読んだら、記録する時に確かめ直さない
  action stepFullAsRead = plan("fullAsRead")          // そのうち、人数で止めたことだけを確かめ直さない
  action stepStopsOnReason = plan("stopsOnReason")    // 理由を選ぶまで、止めない
  action stepBlankClosesNamed = plan("blankClosesNamed")  // 理由の無いまま決めた停止を、後から理由を選んでいても終える
  action stepSecondNotKept = plan("secondNotKept")    // もう止めている間に見た危険を、残さない
  action stepReopenAll = plan("reopenAll")            // 再開したら、決めていない危険の分まで、止めたことを終える
  action stepReopenByGate = plan("reopenByGate")      // 止めた係が、代表の決定を待たずに再開する
  action stepRecountReopens = plan("recountReopens")  // 数え直して空いていれば、危険で止めた分も再開する
  action stepCancelIgnored = plan("cancelIgnored")    // 中止を理由に止めても、危険と人数で止めていなければ入れる

  val neverIntoDanger = not(intoDanger)
  val stopsWhenFull = not(intoFull)
  val neverAfterCancel = not(afterCancel)
  val reopensAfterAll = (kept.union(blank).subseteq(settled) and order.union(orderBlank) == Set() and not(full) and not(cancelled)) implies mayEnter
}
