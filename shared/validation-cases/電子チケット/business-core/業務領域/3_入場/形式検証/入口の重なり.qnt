// 二つの入口と一つの出口が、二枚のチケットを、三つのエリアについて同時に読む。中止、開場、閉場が間に入る。
// 検証する資料：入場の業務知識、入場の永続化、開催の中止の業務連携。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 会場は退場を記録し、エリアBは記録しない。エリアAは、記録する開催と、記録しない開催がある。1のチケットはどのエリアにも、2のチケットは会場だけに入場できるチケット種別である。
module gate_overlap {
  pure val GATES = Set("入口A", "入口B")
  pure val TICKETS = Set(1, 2)
  pure val AREAS = Set("会場", "エリアA", "エリアB")
  pure def entersWith(t: int): Set[str] = if (t == 1) AREAS else Set("会場")

  type Key = (int, str)
  // current は、示されたのが持ち主のチケットか。譲渡前のものなら偽。示した人が持ち主本人かは、答えに使わないので持たない。
  type Request = { key: Key, current: bool, okAtRead: bool }
  type State = {
    recording: Set[str],           // 退場を記録するエリア。主催者が決めた後は変わらない
    record: Key -> str,            // 係が残した記録。「まだ入っていない」「中にいる」「外にいる」。退場を記録しないエリアの「入った」も、「中にいる」とする
    inside: Key -> int,            // 実際に中にいる人数。プロダクトは知らない
    waiting: str -> Set[Request],  // 入口ごとの、確定を待つ入場
    leaving: Set[Key],             // 出口で読み取られ、確定を待つ退場
    phase: str,                    // 「開場前」「開場中」「閉場後」
    cancelled: bool,
    faults: Set[str],              // 検査用。直前の確定の前と後を比べて見つけた、決まりと違う結果
  }
  // 条件を外す所。どれも偽なら、いまの決まりである。
  type Rule = {
    asRead: bool,         // 入場を、読んだ時の答えで決める
    byTicket: bool,       // エリアを分けず、チケットだけで、だれかが中にいるかを見る
    guess: bool,          // 退場を記録しないエリアで、前の人はもう出たとみなして入場させる
    anyShown: bool,       // 譲渡前のチケットでも入場できる
    anyArea: bool,        // チケット種別に含まれないエリアにも入場できる
    afterCancel: bool,    // 中止された開催にも入場できる
    leaveAnywhere: bool,  // 退場を記録しないエリアでも、退場を記録する
    leaveUnentered: bool, // 「中にいる」になっていないチケットでも、退場を記録する
    leaveOnlyOpen: bool,  // 閉場した後の退場を断る
  }
  pure val NOW = { asRead: false, byTicket: false, guess: false, anyShown: false, anyArea: false, afterCancel: false,
    leaveAnywhere: false, leaveUnentered: false, leaveOnlyOpen: false }
  var s: State

  pure def start(recording: Set[str]): State = { recording: recording, record: tuples(TICKETS, AREAS).mapBy(_ => "まだ入っていない"),
    inside: tuples(TICKETS, AREAS).mapBy(_ => 0), waiting: GATES.mapBy(_ => Set()), leaving: Set(),
    phase: "開場前", cancelled: false, faults: Set() }
  action init = { nondet r = Set(Set("会場"), Set("会場", "エリアA")).oneOf() s' = start(r) }
  def recordsLeaving(a: str): bool = s.recording.contains(a)

  // 入場の業務知識「入場」：退場を記録しないエリアでは、そのチケットでまだだれも入場していない。退場を記録するエリアでは、そのチケットが「中にいる」になっていない
  def free(k: Key): bool = s.record.get(k) != "中にいる"
  // 入場の業務知識「入場」：入口の係が来場者のチケットを読み取ると、プロダクトは、答えを決める時点の時刻と記録で、表の五つの条件を確かめる。
  // 入場の業務知識「入場」：主催者が開催を中止していない
  // 入場の業務知識「入場」：開場時刻になっていて、閉場時刻より前である
  // 入場の業務知識「入場」：示されたのが、持ち主のチケットである。譲渡前のチケットは使えない
  // 入場の業務知識「入場」：そのチケット種別で、このエリアに入場できる
  // 入場の業務知識「エリア」：ほかのエリアの入場の記録と退場の記録は、そのエリアへの入場の判断に影響しない。
  def fits(k: Key, current: bool, rule: Rule): bool = and {
    not(s.cancelled) or rule.afterCancel,
    s.phase == "開場中",
    current or rule.anyShown,
    entersWith(k._1).contains(k._2) or rule.anyArea,
    if (rule.byTicket) AREAS.forall(a => free((k._1, a)))
    else free(k) or (rule.guess and not(recordsLeaving(k._2))),
  }

  action read(g: str, t: int, a: str, current: bool): bool = all {
    s.waiting.get(g) == Set(),
    s' = { ...s, faults: Set(),
      waiting: s.waiting.set(g, Set({ key: (t, a), current: current, okAtRead: fits((t, a), current, NOW) })) },
  }
  // 読んだ時の事実で答えず、確かめ直すことと残すことを、一つの操作で行う。
  // 入場の永続化「操作の競合」：同じエリアの入口と出口で読み取りが重なっても、先に残した記録を見てから、後の答えを決める。
  // 入場の業務知識「係の責任範囲」：入口の係は、プロダクトが入場を断った人を中へ通さない。
  action confirm(g: str, rule: Rule): bool = {
    nondet r = s.waiting.get(g).oneOf()
    val ok = if (rule.asRead) r.okAtRead else fits(r.key, r.current, rule)
    val rest = { ...s, waiting: s.waiting.set(g, Set()), faults: Set() }
    val after = if (ok) { ...rest, record: s.record.set(r.key, "中にいる"), inside: s.inside.setBy(r.key, n => n + 1) } else rest
    s' = { ...after, faults: entryFaults(s, r, after) }
  }
  // 出口では、だれも入場していないチケットが示されることもある。
  action readLeave(t: int, a: str): bool = all {
    s.leaving == Set(), s' = { ...s, leaving: Set((t, a)), faults: Set() },
  }
  // 入場の業務知識「係の責任範囲」：出口の係は、実際に外へ出る人のチケットだけを読み取る。
  // 示されたチケットで中にいる人がいれば、その人が外へ出る。退場の記録を断られても、外へ出る。
  // 入場の業務知識「退場の記録」：プロダクトが退場を記録するのは、退場を記録すると主催者が決めたエリアで、そのチケットが「中にいる」になっているときだけである。
  // 入場の業務知識「退場の記録」：入場と違って、プロダクトは、退場のときに時刻と持ち主を確かめない。
  action confirmLeave(rule: Rule): bool = {
    nondet k = s.leaving.oneOf()
    val ok = and { s.record.get(k) == "中にいる" or rule.leaveUnentered, recordsLeaving(k._2) or rule.leaveAnywhere,
      s.phase == "開場中" or not(rule.leaveOnlyOpen) }
    val after = { ...s, leaving: Set(), inside: s.inside.setBy(k, n => if (n > 0) n - 1 else 0), faults: Set(),
      record: if (ok) s.record.set(k, "外にいる") else s.record }
    s' = { ...after, faults: leaveFaults(s, k, after) }
  }
  // 入場の業務知識「入場と退場」：来場者は、チケットを読み取られずにエリアから出ることができる。
  // 入場の業務知識「入場と退場」：退場の記録が無ければ、プロダクトは来場者がまだそのエリアにいると判断する。
  action slipOut(t: int, a: str): bool = all {
    s.inside.get((t, a)) > 0,
    s' = { ...s, inside: s.inside.setBy((t, a), n => n - 1), faults: Set() },
  }
  // 開場時刻と閉場時刻が来る。
  // 入場の業務知識「開場」：その時刻ちょうどから入場できる。
  // 入場の業務知識「閉場」：その時刻ちょうどから、入場を断る。
  // 入場の業務知識「閉場」：閉場だけでは、入場の記録と退場の記録は変わらない。
  action nextPhase = all {
    s.phase != "閉場後", s' = { ...s, phase: if (s.phase == "開場前") "開場中" else "閉場後", faults: Set() },
  }
  // 開催を中止する。
  // 開催の中止の業務連携「中止の条件」：まだ開場時刻になっていない
  action cancel = all { s.phase == "開場前", not(s.cancelled), s' = { ...s, cancelled: true, faults: Set() } }

  action stepWith(rule: Rule): bool = {
    nondet g = GATES.oneOf()
    nondet t = TICKETS.oneOf()
    nondet a = AREAS.oneOf()
    nondet current = Set(true, false).oneOf()
    any { read(g, t, a, current), confirm(g, rule), readLeave(t, a), confirmLeave(rule), slipOut(t, a),
      nextPhase, cancel, s' = s }
  }
  action step = stepWith(NOW)

  // ---- 性質 ----
  // 上の操作の条件を使わず、決まりの文から別に書く。同じ式で正誤を決めると、式が文と違っていても見つからないからである。
  // 確定する直前の状態 b に、入場を断る理由があるか。
  pure def mustRefuse(b: State, r: Request): bool = or {
    // 開催の中止の業務連携「許さない状態の組み合わせ」：チケットの持ち主は替わらず、入場も認められない。
    b.cancelled,
    // 入場の業務知識「開場」：プロダクトは、答えを決める時点が開場時刻より前なら、入場を断る。
    b.phase == "開場前",
    // 入場の業務知識「閉場」：閉場時刻からは、その開催のすべてのエリアで入場を断る。
    b.phase == "閉場後",
    // 入場の業務知識「入場」：譲渡した人も入場できると、新しい持ち主と二人で一枚のチケットを使えてしまう
    not(r.current),
    // 入場の業務知識「入場」：このエリアの分の代金が払われていない
    r.key._1 == 2 and r.key._2 != "会場",
    // 入場の業務知識「退場を記録しないエリアでは、一枚のチケットで一度しか入場できない」：プロダクトには、どちらなのかを見分ける手がかりがないので、二度目の入場をいつも断る。
    not(b.recording.contains(r.key._2)) and b.record.get(r.key) != "まだ入っていない",
    // 入場の業務知識「退場を記録するエリアでは、外へ出た後にまた入場できる」：退場を記録するエリアでも、出口の係がチケットを読み取らなければ、プロダクトは来場者がまだそのエリアにいると判断する。
    b.recording.contains(r.key._2) and not(Set("まだ入っていない", "外にいる").contains(b.record.get(r.key))),
  }
  // 入場を確定した後の状態 after を、確定する直前の状態 b と比べる。中の人が増えていれば、入場が成立している。
  pure def entryFaults(b: State, r: Request, after: State): Set[str] = {
    val entered = after.inside.get(r.key) > b.inside.get(r.key)
    Set(
      { name: "条件がそろっているのに、入場を断った", is: not(mustRefuse(b, r)) and not(entered) },
      { name: "条件が欠けているのに、入場が成立した", is: mustRefuse(b, r) and entered },
      { name: "入場が成立したのに、入場の記録が無い", is: entered and after.record.get(r.key) != "中にいる" },
      { name: "断ったのに、記録が変わった", is: not(entered) and after.record != b.record },
    ).filter(f => f.is).map(f => f.name)
  }
  // 退場を確定した後の状態 after を、確定する直前の状態 b と比べる。
  pure def leaveFaults(b: State, k: Key, after: State): Set[str] = {
    val recordable = b.recording.contains(k._2) and b.record.get(k) == "中にいる"
    Set(
      { name: "記録する退場を断った", is: recordable and after.record.get(k) != "外にいる" },
      { name: "記録する退場が無いのに、記録が変わった", is: not(recordable) and after.record != b.record },
    ).filter(f => f.is).map(f => f.name)
  }

  // 入場の業務知識「常に成り立つ条件」：一枚のチケットで、同じエリアの中に同時にいられるのは一人までである。
  val oneInside = s.inside.keys().forall(k => s.inside.get(k) <= 1)
  // 元の決まりの文は無い。プロダクトは実際に中にいる人数を知らず、記録だけで答えるので、中に人がいれば記録も「中にいる」であることを調べるために足した。
  val insideIsRecorded = s.inside.keys().forall(k => s.inside.get(k) > 0 implies s.record.get(k) == "中にいる")
  // 入場の業務知識「入場」：すべて満たせば、プロダクトは入場を認めて入場の記録を残す。
  val acceptedWhenOk = not(s.faults.contains("条件がそろっているのに、入場を断った")) and not(s.faults.contains("入場が成立したのに、入場の記録が無い"))
  // 入場の業務知識「入場」：一つでも満たさなければ、入場を断り、入場の記録と退場の記録を変えない。
  val refusedWhenNot = not(s.faults.contains("条件が欠けているのに、入場が成立した")) and not(s.faults.contains("断ったのに、記録が変わった"))
  // 入場の業務知識「退場の記録」：入場と違って、プロダクトは、退場のときに時刻と持ち主を確かめない。
  // 入場の業務知識「閉場」：退場を記録するエリアでは、閉場後も出口の係が退場を記録すると、そのチケットは「外にいる」になる。
  val leaveRecorded = not(s.faults.contains("記録する退場を断った"))
  // 入場の業務知識「退場の記録」：どちらの場合も、プロダクトは退場の記録を断り、前の記録をそのまま残す。
  val leaveRefusedWhenNone = not(s.faults.contains("記録する退場が無いのに、記録が変わった"))

  action begin = s' = start(Set("会場"))
  action beginBoth = s' = start(Set("会場", "エリアA"))
  action entered(g: str, t: int, a: str): bool = read(g, t, a, true).then(confirm(g, NOW))
  run venueThenAreaTest =
    begin.then(nextPhase).then(entered("入口A", 1, "会場")).then(entered("入口B", 1, "エリアA"))
      .expect(Set("会場", "エリアA").forall(a => s.record.get((1, a)) == "中にいる"))
  // どちらも退場を記録しない二つのエリアに、続けて入場する。前のエリアの記録は変わらない。
  run otherAreaTest =
    begin.then(nextPhase).then(entered("入口A", 1, "エリアA")).then(entered("入口B", 1, "エリアB"))
      .expect(Set("エリアA", "エリアB").forall(a => s.record.get((1, a)) == "中にいる") and s.faults == Set())
  // 会場もエリアAも退場を記録する。会場の退場を記録しても、エリアAは「中にいる」のままである。
  run leaveVenueOnlyTest =
    beginBoth.then(nextPhase).then(entered("入口A", 1, "会場")).then(entered("入口B", 1, "エリアA"))
      .then(readLeave(1, "会場")).then(confirmLeave(NOW))
      .expect(s.record.get((1, "会場")) == "外にいる" and s.record.get((1, "エリアA")) == "中にいる" and s.faults == Set())
  run leftThenReturnedTest =
    begin.then(nextPhase).then(entered("入口A", 1, "会場")).then(readLeave(1, "会場")).then(confirmLeave(NOW))
      .expect(s.record.get((1, "会場")) == "外にいる")
      .then(entered("入口B", 1, "会場")).expect(s.inside.get((1, "会場")) == 1)
  run leftAfterCloseTest =
    begin.then(nextPhase).then(entered("入口A", 1, "会場")).then(nextPhase).then(readLeave(1, "会場")).then(confirmLeave(NOW))
      .expect(s.record.get((1, "会場")) == "外にいる")
  run bothGatesReadTest =
    begin.then(nextPhase).then(read("入口A", 1, "エリアA", true)).then(read("入口B", 1, "エリアA", true))
      .expect(GATES.forall(g => s.waiting.get(g).forall(r => r.okAtRead)))
      .then(confirm("入口A", NOW)).then(confirm("入口B", NOW))
      .expect(s.inside.get((1, "エリアA")) == 1)
  run enterMeetsLeaveTest =
    begin.then(nextPhase).then(entered("入口A", 1, "会場")).then(readLeave(1, "会場")).then(entered("入口B", 1, "会場"))
      .expect(s.record.get((1, "会場")) == "中にいる" and s.inside.get((1, "会場")) == 1)
  run closeMeetsEntryTest =
    begin.then(nextPhase).then(read("入口A", 1, "会場", true)).expect(s.waiting.get("入口A").forall(r => r.okAtRead)).then(nextPhase)
      .then(confirm("入口A", NOW)).expect(s.record.get((1, "会場")) == "まだ入っていない")
  // 開場の前に読み取っても、答えを決める時に開場していれば入場できる。開場していなければ断る。
  run openMeetsEntryTest =
    begin.then(entered("入口A", 1, "会場")).expect(s.record.get((1, "会場")) == "まだ入っていない")
      .then(read("入口A", 1, "会場", true)).then(nextPhase).then(confirm("入口A", NOW)).expect(s.record.get((1, "会場")) == "中にいる")
  run cancelledThenShownTest =
    begin.then(cancel).then(nextPhase).then(entered("入口A", 1, "会場")).expect(s.record.get((1, "会場")) == "まだ入っていない")
  // 譲渡前のチケットと、会場だけに入場できるチケットで、エリアAに入場しようとする。
  run wrongTicketRefusedTest =
    begin.then(nextPhase).then(read("入口A", 1, "エリアA", false)).then(confirm("入口A", NOW)).then(entered("入口B", 2, "エリアA"))
      .expect(TICKETS.forall(t => s.record.get((t, "エリアA")) == "まだ入っていない"))
  // だれも入場していないチケットが出口で示されても、退場は記録されず、そのチケットで入場できる。
  run leaveWithoutEntryTest =
    begin.then(nextPhase).then(readLeave(1, "会場")).then(confirmLeave(NOW)).expect(s.record.get((1, "会場")) == "まだ入っていない")
      .then(entered("入口A", 1, "会場")).expect(s.inside.get((1, "会場")) == 1)
}
