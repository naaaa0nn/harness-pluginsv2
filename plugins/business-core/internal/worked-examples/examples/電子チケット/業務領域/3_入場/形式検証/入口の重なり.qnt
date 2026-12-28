// 二つの入口と一つの出口が、二枚のチケットを、二つのエリアについて同時に読む。閉場が間に入る。
// 会場は退場を記録し、エリアAは記録しない。
module gate_overlap {
  pure val GATES = Set("入口A", "入口B")
  pure val TICKETS = Set(1, 2)
  pure val AREAS = Set("会場", "エリアA")
  pure def recordsLeaving(a: str): bool = a == "会場"

  type Key = (int, str)
  type Request = { key: Key, okAtRead: bool }
  type State = {
    record: Key -> str,            // 係が残した記録。「まだ」「中」「外」
    inside: Key -> int,            // 実際に中にいる人数。プロダクトは知らない
    waiting: str -> Set[Request],  // 入口ごとの、確定を待つ入場
    leaving: Set[Key],             // 出口で読み取られ、確定を待つ退場
    open: bool,                    // 開場から閉場まで
    enteredAfterClose: bool,       // 閉場した後に入場が成立した
    refusedFirst: bool,            // 開場中で、まだだれも入っていないエリアへの入場を断った
    refusedAfterLeave: bool,       // 開場中で、退場が記録された後の入場を断った
    leaveRefused: bool,            // 退場を記録するエリアから出る人の退場を断った
  }
  // 条件を外す所。どれも偽なら、いまの決まりである。asRead：入場を、読んだ時の答えで決める。
  // byTicket：エリアを分けない。leaveOnlyOpen：閉場した後の退場を断る。guess：退場を記録しないエリアで、もう出たとみなして入れる。
  type Rule = { asRead: bool, byTicket: bool, guess: bool, leaveOnlyOpen: bool }
  pure val NOW = { asRead: false, byTicket: false, guess: false, leaveOnlyOpen: false }
  var s: State

  action init = s' = { record: tuples(TICKETS, AREAS).mapBy(_ => "まだ"),
    inside: tuples(TICKETS, AREAS).mapBy(_ => 0), waiting: GATES.mapBy(_ => Set()), leaving: Set(),
    open: true, enteredAfterClose: false, refusedFirst: false, refusedAfterLeave: false, leaveRefused: false }

  def free(k: Key): bool = s.record.get(k) != "中"
  def fits(k: Key, rule: Rule): bool = and {
    s.open,
    if (rule.byTicket) AREAS.forall(a => free((k._1, a)))
    else free(k) or (rule.guess and not(recordsLeaving(k._2))),
  }

  action read(g: str, t: int, a: str): bool = all {
    s.waiting.get(g) == Set(),
    s' = { ...s, waiting: s.waiting.set(g, Set({ key: (t, a), okAtRead: fits((t, a), NOW) })) },
  }
  action confirm(g: str, rule: Rule): bool = {
    nondet r = s.waiting.get(g).oneOf()
    val ok = if (rule.asRead) r.okAtRead else fits(r.key, rule)
    s' = { ...s, waiting: s.waiting.set(g, Set()),
      record: if (ok) s.record.set(r.key, "中") else s.record,
      inside: if (ok) s.inside.setBy(r.key, n => n + 1) else s.inside,
      enteredAfterClose: s.enteredAfterClose or (ok and not(s.open)),
      refusedFirst: s.refusedFirst or (not(ok) and s.open and s.record.get(r.key) == "まだ"),
      refusedAfterLeave: s.refusedAfterLeave or (not(ok) and s.open and s.record.get(r.key) == "外") }
  }
  // 係が出口で読み取るのは、実際に外へ出る人のチケットだけである。
  action readLeave(t: int, a: str): bool = all {
    s.leaving == Set(), recordsLeaving(a), s.inside.get((t, a)) > 0,
    s' = { ...s, leaving: Set((t, a)) },
  }
  action confirmLeave(rule: Rule): bool = {
    nondet k = s.leaving.oneOf()
    val ok = s.record.get(k) == "中" and (s.open or not(rule.leaveOnlyOpen))
    s' = { ...s, leaving: Set(), inside: s.inside.setBy(k, n => n - 1),
      record: if (ok) s.record.set(k, "外") else s.record,
      leaveRefused: s.leaveRefused or not(ok) }
  }
  // 出口で読み取られずに外へ出る。記録は変わらない。
  action slipOut(t: int, a: str): bool = all {
    s.inside.get((t, a)) > 0, not(s.leaving.contains((t, a))),
    s' = { ...s, inside: s.inside.setBy((t, a), n => n - 1) },
  }
  action close = all { s.open, s' = { ...s, open: false } }

  action stepWith(rule: Rule): bool = {
    nondet g = GATES.oneOf()
    nondet t = TICKETS.oneOf()
    nondet a = AREAS.oneOf()
    any { read(g, t, a), confirm(g, rule), readLeave(t, a), confirmLeave(rule), slipOut(t, a), close, s' = s }
  }
  action step = stepWith(NOW)

  val oneInside = s.inside.keys().forall(k => s.inside.get(k) <= 1)
  val noEntryAfterClose = not(s.enteredAfterClose)
  val firstEntryAccepted = not(s.refusedFirst)
  val returnAccepted = not(s.refusedAfterLeave)
  val leaveRecorded = not(s.leaveRefused)

  action entered(g: str, t: int, a: str): bool = read(g, t, a).then(confirm(g, NOW))
  run venueThenAreaTest =
    init.then(entered("入口A", 1, "会場")).then(entered("入口B", 1, "エリアA"))
      .expect(AREAS.forall(a => s.record.get((1, a)) == "中"))
  run leftThenReturnedTest =
    init.then(entered("入口A", 1, "会場")).then(readLeave(1, "会場")).then(confirmLeave(NOW))
      .expect(s.record.get((1, "会場")) == "外")
      .then(entered("入口B", 1, "会場")).expect(s.inside.get((1, "会場")) == 1)
  run leftAfterCloseTest =
    init.then(entered("入口A", 1, "会場")).then(close).then(readLeave(1, "会場")).then(confirmLeave(NOW))
      .expect(s.record.get((1, "会場")) == "外")
  run bothGatesReadTest =
    init.then(read("入口A", 1, "エリアA")).then(read("入口B", 1, "エリアA"))
      .expect(GATES.forall(g => s.waiting.get(g).forall(r => r.okAtRead)))
      .then(confirm("入口A", NOW)).then(confirm("入口B", NOW))
      .expect(s.inside.get((1, "エリアA")) == 1)
  run enterMeetsLeaveTest =
    init.then(entered("入口A", 1, "会場")).then(readLeave(1, "会場")).then(entered("入口B", 1, "会場"))
      .expect(s.record.get((1, "会場")) == "中" and s.inside.get((1, "会場")) == 1)
}
