// 二つの入口と一つの出口が、二枚のチケットを、二つのエリアについて同時に読む。中止、開場、閉場が間に入る。
// 検証する資料：入場の抽象モデル。注記の I、A、O、P は、その資料の記号である。
// 会場は退場を記録し、エリアAは記録しない。1のチケットは両方に、2のチケットは会場だけに入場できるチケット種別である。
module gate_overlap {
  pure val GATES = Set("入口A", "入口B")
  pure val TICKETS = Set(1, 2)
  pure val AREAS = Set("会場", "エリアA")
  pure def recordsLeaving(a: str): bool = a == "会場"
  pure def entersWith(t: int): Set[str] = if (t == 1) AREAS else Set("会場")

  type Key = (int, str)
  // current は、示されたのが持ち主のチケットか。譲渡前のものなら偽。
  type Request = { key: Key, current: bool, okAtRead: bool }
  type State = {
    record: Key -> str,            // 係が残した記録。「まだ」「中」「外」
    inside: Key -> int,            // 実際に中にいる人数。プロダクトは知らない
    waiting: str -> Set[Request],  // 入口ごとの、確定を待つ入場
    leaving: Set[Key],             // 出口で読み取られ、確定を待つ退場
    phase: str,                    // 「開場前」「開場中」「閉場後」
    cancelled: bool,
    enteredOutOfTime: bool,        // 検査用。開場していない時か、中止された開催で、入場が成立した
    enteredWrongly: bool,          // 検査用。持ち主のチケットでないか、チケット種別に含まれないエリアで、入場が成立した
    refusedThoughOk: bool,         // 検査用。条件がそろっているのに、入場を断った
    leaveRefused: bool,            // 検査用。退場を記録するエリアから出る人の、退場を断った
  }
  // 条件を外す所。どれも偽なら、いまの決まりである。
  type Rule = {
    asRead: bool,         // 入場を、読んだ時の答えで決める
    byTicket: bool,       // エリアを分けず、チケットだけで、だれかが中にいるかを見る
    guess: bool,          // 退場を記録しないエリアで、前の人はもう出たとみなして入場させる
    anyShown: bool,       // 譲渡前のチケットでも入場できる
    anyArea: bool,        // チケット種別に含まれないエリアにも入場できる
    leaveAnywhere: bool,  // 退場を記録しないエリアでも、退場を記録する
    leaveOnlyOpen: bool,  // 閉場した後の退場を断る
  }
  pure val NOW = { asRead: false, byTicket: false, guess: false, anyShown: false, anyArea: false,
    leaveAnywhere: false, leaveOnlyOpen: false }
  var s: State

  action init = s' = { record: tuples(TICKETS, AREAS).mapBy(_ => "まだ"),
    inside: tuples(TICKETS, AREAS).mapBy(_ => 0), waiting: GATES.mapBy(_ => Set()), leaving: Set(),
    phase: "開場前", cancelled: false, enteredOutOfTime: false, enteredWrongly: false,
    refusedThoughOk: false, leaveRefused: false }

  def inTime = s.phase == "開場中" and not(s.cancelled)
  def rightTicket(k: Key, current: bool): bool = current and entersWith(k._1).contains(k._2)
  def free(k: Key): bool = s.record.get(k) != "中"
  // O3 の事前条件
  def fits(k: Key, current: bool, rule: Rule): bool = and {
    inTime,
    current or rule.anyShown,
    entersWith(k._1).contains(k._2) or rule.anyArea,
    if (rule.byTicket) AREAS.forall(a => free((k._1, a)))
    else free(k) or (rule.guess and not(recordsLeaving(k._2))),
  }

  action read(g: str, t: int, a: str, current: bool): bool = all {
    s.waiting.get(g) == Set(),
    s' = { ...s, waiting: s.waiting.set(g, Set({ key: (t, a), current: current, okAtRead: fits((t, a), current, NOW) })) },
  }
  // 確かめ直すことと残すことを、一歩で行う（P1）。
  action confirm(g: str, rule: Rule): bool = {
    nondet r = s.waiting.get(g).oneOf()
    val ok = if (rule.asRead) r.okAtRead else fits(r.key, r.current, rule)
    s' = { ...s, waiting: s.waiting.set(g, Set()),
      record: if (ok) s.record.set(r.key, "中") else s.record,
      inside: if (ok) s.inside.setBy(r.key, n => n + 1) else s.inside,
      enteredOutOfTime: s.enteredOutOfTime or (ok and not(inTime)),
      enteredWrongly: s.enteredWrongly or (ok and not(rightTicket(r.key, r.current))),
      refusedThoughOk: s.refusedThoughOk or (not(ok) and fits(r.key, r.current, NOW)) }
  }
  // 係が出口で読み取るのは、実際に外へ出る人のチケットだけである（P3）。
  action readLeave(t: int, a: str): bool = all {
    s.leaving == Set(), s.inside.get((t, a)) > 0,
    s' = { ...s, leaving: Set((t, a)) },
  }
  action confirmLeave(rule: Rule): bool = {
    nondet k = s.leaving.oneOf()
    val ok = and { s.record.get(k) == "中", recordsLeaving(k._2) or rule.leaveAnywhere,
      s.phase == "開場中" or not(rule.leaveOnlyOpen) }
    s' = { ...s, leaving: Set(), inside: s.inside.setBy(k, n => n - 1),
      record: if (ok) s.record.set(k, "外") else s.record,
      leaveRefused: s.leaveRefused or (recordsLeaving(k._2) and not(ok)) }
  }
  // 出口で読み取られずに外へ出る。記録は変わらない。
  action slipOut(t: int, a: str): bool = all {
    s.inside.get((t, a)) > 0, not(s.leaving.contains((t, a))),
    s' = { ...s, inside: s.inside.setBy((t, a), n => n - 1) },
  }
  // 開場時刻と閉場時刻が来る。
  action nextPhase = all {
    s.phase != "閉場後", s' = { ...s, phase: if (s.phase == "開場前") "開場中" else "閉場後" },
  }
  // O6 開催を中止する。開場時刻より前だけである。
  action cancel = all { s.phase == "開場前", not(s.cancelled), s' = { ...s, cancelled: true } }

  action stepWith(rule: Rule): bool = {
    nondet g = GATES.oneOf()
    nondet t = TICKETS.oneOf()
    nondet a = AREAS.oneOf()
    nondet current = Set(true, false).oneOf()
    any { read(g, t, a, current), confirm(g, rule), readLeave(t, a), confirmLeave(rule), slipOut(t, a),
      nextPhase, cancel, s' = s }
  }
  action step = stepWith(NOW)

  // I1 一枚のチケットで、同じエリアの中に実際にいるのは、一人までである。
  val oneInside = s.inside.keys().forall(k => s.inside.get(k) <= 1)
  // I2 中に人がいれば、記録も「中にいる」である。
  val insideIsRecorded = s.inside.keys().forall(k => s.inside.get(k) > 0 implies s.record.get(k) == "中")
  // I3 退場を記録しないエリアに、退場の記録は無い。
  val noLeaveWhereNotRecorded = s.record.keys().forall(k => s.record.get(k) == "外" implies recordsLeaving(k._2))
  // I4、A2 入場は、中止されていない開催の、開場から閉場の前までに成立している。
  val enteredInTime = not(s.enteredOutOfTime)
  // I5、A2 入場は、持ち主のチケットで、チケット種別に含まれるエリアに成立している。
  val enteredRightly = not(s.enteredWrongly)
  // A1 入場の条件がそろえば断らない。A3 退場を記録するエリアから出る人の退場は、閉場の後でも断らない。
  val acceptedWhenOk = not(s.refusedThoughOk)
  val leaveRecorded = not(s.leaveRefused)

  action entered(g: str, t: int, a: str): bool = read(g, t, a, true).then(confirm(g, NOW))
  run venueThenAreaTest =
    init.then(nextPhase).then(entered("入口A", 1, "会場")).then(entered("入口B", 1, "エリアA"))
      .expect(AREAS.forall(a => s.record.get((1, a)) == "中"))
  run leftThenReturnedTest =
    init.then(nextPhase).then(entered("入口A", 1, "会場")).then(readLeave(1, "会場")).then(confirmLeave(NOW))
      .expect(s.record.get((1, "会場")) == "外")
      .then(entered("入口B", 1, "会場")).expect(s.inside.get((1, "会場")) == 1)
  run leftAfterCloseTest =
    init.then(nextPhase).then(entered("入口A", 1, "会場")).then(nextPhase).then(readLeave(1, "会場")).then(confirmLeave(NOW))
      .expect(s.record.get((1, "会場")) == "外")
  run bothGatesReadTest =
    init.then(nextPhase).then(read("入口A", 1, "エリアA", true)).then(read("入口B", 1, "エリアA", true))
      .expect(GATES.forall(g => s.waiting.get(g).forall(r => r.okAtRead)))
      .then(confirm("入口A", NOW)).then(confirm("入口B", NOW))
      .expect(s.inside.get((1, "エリアA")) == 1)
  run enterMeetsLeaveTest =
    init.then(nextPhase).then(entered("入口A", 1, "会場")).then(readLeave(1, "会場")).then(entered("入口B", 1, "会場"))
      .expect(s.record.get((1, "会場")) == "中" and s.inside.get((1, "会場")) == 1)
  run closeMeetsEntryTest =
    init.then(nextPhase).then(read("入口A", 1, "会場", true)).expect(s.waiting.get("入口A").forall(r => r.okAtRead)).then(nextPhase)
      .then(confirm("入口A", NOW)).expect(s.record.get((1, "会場")) == "まだ")
  run cancelledThenShownTest =
    init.then(cancel).then(nextPhase).then(entered("入口A", 1, "会場")).expect(s.record.get((1, "会場")) == "まだ")
  // 譲渡前のチケットと、会場だけに入場できるチケットで、エリアAに入場しようとする。
  run wrongTicketRefusedTest =
    init.then(nextPhase).then(read("入口A", 1, "エリアA", false)).then(confirm("入口A", NOW)).then(entered("入口B", 2, "エリアA"))
      .expect(TICKETS.forall(t => s.record.get((t, "エリアA")) == "まだ"))
}
