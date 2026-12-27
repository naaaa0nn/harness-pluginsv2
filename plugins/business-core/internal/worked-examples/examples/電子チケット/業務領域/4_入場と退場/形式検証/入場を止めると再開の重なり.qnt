// 危険を見て止めることと、代表が再開を決めることと、入場の記録が重なっても、危険が残っている入口へ人を入れないか。
// 決まり：入場と退場の業務知識の「入場を止める」「止めた入場を再開する」「中の人数を数え直す」、入場と退場の永続化の「入場を止めていないこと」。
//
//   neverIntoDanger      だれかが見て、代表がまだ無くなったと決めていない危険がある間は、入場を記録しない
//   stopsWhenFull        中の人数が合わないか、定員に達して止めた間は、入場を記録しない
//   neverAfterCancel     中止を理由に止めた後は、入場を記録しない
//   reopensAfterAll      どの停止についても代表の決定が端末に入り、人数でも中止でも止めていなければ、また入れられる
//
// 係は、押した時に止め、理由は後で選ぶ。代表は、理由が無いまま知らされることもある。
// 代表が知るのは、係が残した停止だけで、人が伝える間は遅れる。代表が「無くなった」と決めた危険は、本当に無くなったとする。
// 危険は三つまで、同時に進む入場の判定は二つまでである。
//
//   quint verify "入場を止めると再開の重なり.qnt" --backend=tlc --invariants neverIntoDanger stopsWhenFull neverAfterCancel reopensAfterAll → 違反なし
//   quint test "入場を止めると再開の重なり.qnt"
module stop_and_reopen {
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
  action add(d: int): bool = all {
    danger.get(d) == "none", danger' = danger.set(d, "seen"),
    kept' = kept.union(blank).union(Set(d)), blank' = Set(),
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
  // 代表の決定を、端末に入れて再開する。代表が決めた停止だけを終える。理由の無いまま決めた停止は、いまも理由が無い時だけ終える。
  action reopen = all {
    order.union(orderBlank) != Set(), not(cancelled), reopened' = reopened.union(order), blank' = blank.exclude(orderBlank),
    order' = Set(), orderBlank' = Set(), settled' = settled, danger' = danger, kept' = kept, became' = became, keepTold, keepGate, keepLanes,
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
    nondet e = DANGERS.oneOf()
    nondet l = LANES.oneOf()
    any { press(d), name(d), nameOther(e, d), add(d), tell(d), decide(d), decideBlank(d), reopen, becomeFull, recount, hearCancel, readEntry(l), record(l), stutter }
  }

  val neverIntoDanger = not(intoDanger)
  val stopsWhenFull = not(intoFull)
  val neverAfterCancel = not(afterCancel)
  val reopensAfterAll = (kept.union(blank).subseteq(settled) and order.union(orderBlank) == Set() and not(full) and not(cancelled)) implies mayEnter

  // 正常に終わった例：雷を見て止め、理由を選び、代表が決めて再開し、また人が入る。
  run stopAndReopenTest = init.then(press(1)).then(name(1)).then(tell(1)).then(decide(1)).then(reopen).then(readEntry(1)).then(record(1)).expect(mayEnter and not(intoDanger))
  // 正常に終わった例：理由を選ばないまま、代表が決めて再開する。
  run reopenWithoutReasonTest = init.then(press(1)).expect(not(mayEnter)).then(tell(1)).then(decideBlank(1)).then(reopen).expect(mayEnter)
  // 場面に届いた例：入れてよいと読んだ後に、係が止める。理由は、まだ選んでいない。
  run stoppedMeanwhileTest = init.then(readEntry(1)).then(press(1)).then(record(1)).expect(not(intoDanger) and not(mayEnter))
  // 場面に届いた例：雷で止めている間に、押し合いを見る。雷についての再開が届いても、まだ入れない。
  run secondDangerTest = init.then(press(1)).then(name(1)).then(tell(1)).then(decide(1)).then(add(2)).then(reopen).expect(not(mayEnter)).then(tell(2)).then(decide(2)).then(reopen).expect(mayEnter)
  // 場面に届いた例：理由の無いまま再開が決まった後に、係が別の危険を見て、それを理由に選ぶ。届いた再開では、入れない。
  run reasonAfterDecisionTest = init.then(press(1)).then(tell(1)).then(decideBlank(1)).then(nameOther(1, 2)).then(reopen).expect(not(mayEnter)).then(tell(2)).then(decide(2)).then(reopen).expect(mayEnter)
  // 場面に届いた例：危険と人数の、両方で止めている。数え直しても、危険の分は止めたままである。
  run bothReasonsTest = init.then(becomeFull).then(press(1)).then(recount).expect(not(mayEnter))
  // 場面に届いた例：再開が決まった後に、中止を理由に止める。
  run cancelledBeforeReopenTest = init.then(press(1)).then(name(1)).then(tell(1)).then(decide(1)).then(hearCancel).then(reopen).fail()
}
