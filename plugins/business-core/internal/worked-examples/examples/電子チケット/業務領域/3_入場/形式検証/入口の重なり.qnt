// 二つの入口と一つの出口が、二枚のチケットを、二つのエリアについて同時に読む。中止、開場、閉場が間に入る。
// 検証する資料：入場の業務知識、入場の永続化、開催の中止の業務連携。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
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
    record: Key -> str,            // 係が残した記録。「まだ入っていない」「中にいる」「外にいる」。退場を記録しないエリアの「入った」も、「中にいる」とする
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

  action init = s' = { record: tuples(TICKETS, AREAS).mapBy(_ => "まだ入っていない"),
    inside: tuples(TICKETS, AREAS).mapBy(_ => 0), waiting: GATES.mapBy(_ => Set()), leaving: Set(),
    phase: "開場前", cancelled: false, enteredOutOfTime: false, enteredWrongly: false,
    refusedThoughOk: false, leaveRefused: false }

  // 入場の業務知識「入場」：主催者が開催を中止していない
  // 入場の業務知識「入場」：開場時刻になっていて、閉場時刻より前である
  def inTime = s.phase == "開場中" and not(s.cancelled)
  // 入場の業務知識「入場」：示されたのが、持ち主のチケットである。譲渡前のチケットは使えない
  // 入場の業務知識「入場」：そのチケット種別で、このエリアに入場できる
  def rightTicket(k: Key, current: bool): bool = current and entersWith(k._1).contains(k._2)
  // 入場の業務知識「入場」：退場を記録しないエリアでは、そのチケットでまだだれも入場していない。退場を記録するエリアでは、そのチケットが「中にいる」になっていない
  def free(k: Key): bool = s.record.get(k) != "中にいる"
  // 入場の業務知識「入場」：入口の係が来場者のチケットを読み取ると、プロダクトは表の五つの条件を確かめる。
  // 入場の業務知識「エリア」：ほかのエリアの入場の記録と退場の記録は、そのエリアへの入場の判断に影響しない。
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
  // 読んだ時の事実で答えず、確かめ直すことと残すことを、一つの操作で行う。
  // 入場の永続化「操作の競合」：同じエリアの入口と出口で読み取りが重なっても、先に残した記録を見てから、後の答えを決める。
  action confirm(g: str, rule: Rule): bool = {
    nondet r = s.waiting.get(g).oneOf()
    val ok = if (rule.asRead) r.okAtRead else fits(r.key, r.current, rule)
    s' = { ...s, waiting: s.waiting.set(g, Set()),
      record: if (ok) s.record.set(r.key, "中にいる") else s.record,
      inside: if (ok) s.inside.setBy(r.key, n => n + 1) else s.inside,
      enteredOutOfTime: s.enteredOutOfTime or (ok and not(inTime)),
      enteredWrongly: s.enteredWrongly or (ok and not(rightTicket(r.key, r.current))),
      refusedThoughOk: s.refusedThoughOk or (not(ok) and fits(r.key, r.current, NOW)) }
  }
  // 入場の業務知識「係の責任範囲」：出口の係は、実際に外へ出る人のチケットだけを読み取る。
  action readLeave(t: int, a: str): bool = all {
    s.leaving == Set(), s.inside.get((t, a)) > 0,
    s' = { ...s, leaving: Set((t, a)) },
  }
  // 入場の業務知識「退場の記録」：プロダクトが退場を記録するのは、退場を記録すると主催者が決めたエリアで、そのチケットが「中にいる」になっているときだけである。
  // 入場の業務知識「退場の記録」：入場と違って、プロダクトは、退場のときに時刻と持ち主を確かめない。
  action confirmLeave(rule: Rule): bool = {
    nondet k = s.leaving.oneOf()
    val ok = and { s.record.get(k) == "中にいる", recordsLeaving(k._2) or rule.leaveAnywhere,
      s.phase == "開場中" or not(rule.leaveOnlyOpen) }
    s' = { ...s, leaving: Set(), inside: s.inside.setBy(k, n => n - 1),
      record: if (ok) s.record.set(k, "外にいる") else s.record,
      leaveRefused: s.leaveRefused or (recordsLeaving(k._2) and not(ok)) }
  }
  // 入場の業務知識「入場と退場」：来場者は、チケットを読み取られずにエリアから出ることができる。
  // 入場の業務知識「入場と退場」：退場の記録が無ければ、プロダクトは来場者がまだそのエリアにいると判断する。
  action slipOut(t: int, a: str): bool = all {
    s.inside.get((t, a)) > 0, not(s.leaving.contains((t, a))),
    s' = { ...s, inside: s.inside.setBy((t, a), n => n - 1) },
  }
  // 開場時刻と閉場時刻が来る。
  // 入場の業務知識「開場」：その時刻ちょうどから入場できる。
  // 入場の業務知識「閉場」：その時刻ちょうどから、入場を断る。
  // 入場の業務知識「閉場」：閉場だけでは、入場の記録と退場の記録は変わらない。
  action nextPhase = all {
    s.phase != "閉場後", s' = { ...s, phase: if (s.phase == "開場前") "開場中" else "閉場後" },
  }
  // 開催を中止する。
  // 開催の中止の業務連携「中止の条件」：まだ開場時刻になっていない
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

  // 入場の業務知識「常に成り立つ条件」：一枚のチケットで、同じエリアの中に同時にいられるのは一人までである。
  val oneInside = s.inside.keys().forall(k => s.inside.get(k) <= 1)
  // 元の決まりの文は無い。プロダクトは実際に中にいる人数を知らず、記録だけで答えるので、中に人がいれば記録も「中にいる」であることを調べるために足した。
  val insideIsRecorded = s.inside.keys().forall(k => s.inside.get(k) > 0 implies s.record.get(k) == "中にいる")
  // 入場の業務知識「退場の記録」：プロダクトが退場を記録するのは、退場を記録すると主催者が決めたエリアで、そのチケットが「中にいる」になっているときだけである。
  val noLeaveWhereNotRecorded = s.record.keys().forall(k => s.record.get(k) == "外にいる" implies recordsLeaving(k._2))
  // 入場の業務知識「入場」：主催者が開催を中止していない
  // 入場の業務知識「入場」：開場時刻になっていて、閉場時刻より前である
  // 入場の業務知識「入場」：一つでも満たさなければ、入場を断り、入場の記録と退場の記録を変えない。
  val enteredInTime = not(s.enteredOutOfTime)
  // 入場の業務知識「入場」：示されたのが、持ち主のチケットである。譲渡前のチケットは使えない
  // 入場の業務知識「入場」：そのチケット種別で、このエリアに入場できる
  // 入場の業務知識「入場」：一つでも満たさなければ、入場を断り、入場の記録と退場の記録を変えない。
  val enteredRightly = not(s.enteredWrongly)
  // 入場の業務知識「入場」：すべて満たせば、プロダクトは入場を認めて入場の記録を残す。
  val acceptedWhenOk = not(s.refusedThoughOk)
  // 入場の業務知識「退場の記録」：入場と違って、プロダクトは、退場のときに時刻と持ち主を確かめない。
  // 入場の業務知識「閉場」：退場を記録するエリアでは、閉場後も出口の係が退場を記録すると、そのチケットは「外にいる」になる。
  val leaveRecorded = not(s.leaveRefused)

  action entered(g: str, t: int, a: str): bool = read(g, t, a, true).then(confirm(g, NOW))
  run venueThenAreaTest =
    init.then(nextPhase).then(entered("入口A", 1, "会場")).then(entered("入口B", 1, "エリアA"))
      .expect(AREAS.forall(a => s.record.get((1, a)) == "中にいる"))
  run leftThenReturnedTest =
    init.then(nextPhase).then(entered("入口A", 1, "会場")).then(readLeave(1, "会場")).then(confirmLeave(NOW))
      .expect(s.record.get((1, "会場")) == "外にいる")
      .then(entered("入口B", 1, "会場")).expect(s.inside.get((1, "会場")) == 1)
  run leftAfterCloseTest =
    init.then(nextPhase).then(entered("入口A", 1, "会場")).then(nextPhase).then(readLeave(1, "会場")).then(confirmLeave(NOW))
      .expect(s.record.get((1, "会場")) == "外にいる")
  run bothGatesReadTest =
    init.then(nextPhase).then(read("入口A", 1, "エリアA", true)).then(read("入口B", 1, "エリアA", true))
      .expect(GATES.forall(g => s.waiting.get(g).forall(r => r.okAtRead)))
      .then(confirm("入口A", NOW)).then(confirm("入口B", NOW))
      .expect(s.inside.get((1, "エリアA")) == 1)
  run enterMeetsLeaveTest =
    init.then(nextPhase).then(entered("入口A", 1, "会場")).then(readLeave(1, "会場")).then(entered("入口B", 1, "会場"))
      .expect(s.record.get((1, "会場")) == "中にいる" and s.inside.get((1, "会場")) == 1)
  run closeMeetsEntryTest =
    init.then(nextPhase).then(read("入口A", 1, "会場", true)).expect(s.waiting.get("入口A").forall(r => r.okAtRead)).then(nextPhase)
      .then(confirm("入口A", NOW)).expect(s.record.get((1, "会場")) == "まだ入っていない")
  run cancelledThenShownTest =
    init.then(cancel).then(nextPhase).then(entered("入口A", 1, "会場")).expect(s.record.get((1, "会場")) == "まだ入っていない")
  // 譲渡前のチケットと、会場だけに入場できるチケットで、エリアAに入場しようとする。
  run wrongTicketRefusedTest =
    init.then(nextPhase).then(read("入口A", 1, "エリアA", false)).then(confirm("入口A", NOW)).then(entered("入口B", 2, "エリアA"))
      .expect(TICKETS.forall(t => s.record.get((t, "エリアA")) == "まだ入っていない"))
}
