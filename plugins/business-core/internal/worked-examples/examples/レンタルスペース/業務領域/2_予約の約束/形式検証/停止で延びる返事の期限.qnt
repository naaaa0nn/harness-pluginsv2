// 受け付けが止まって返事の期限が延びるとき、承認、取り下げ、期限切れ、次の人の申込みがどの順で来ても、答えが一つに決まるか。
// 確かめる決まりと、性質の名前：
//   申込みと成立の業務知識「受け付けが止まっていた長さだけ、期限を延ばす」  extendedBeforeExpiry、approvedInTime、beforeStart
//   申込みと成立の業務知識「出来事の順序」、「遷移制約」                      oneHolder、endedStays
//
// 時刻は整数で表す。元の期限は3、始まりは6。止まっている間は、承認も、取り下げも、次の人の申込みも受け付けない。
// 止まったことに気づかず、後で分かることがある。期限は、分かっている停止だけで延ばす。
// 捨てたもの：代金、変更、何を見て停止と気づくか。
//
//   quint verify "停止で延びる返事の期限.qnt" --backend=tlc --invariants extendedBeforeExpiry approvedInTime beforeStart oneHolder endedStays
//   quint test "停止で延びる返事の期限.qnt"
module extended_deadline {
  pure val REPLY_BY: int = 3
  pure val START: int = 6
  pure val LAST: int = 8
  type State = {
    now: int,
    open: bool,               // 受け付けている
    noticed: bool,            // いまの停止に、運営が気づいている
    known: Set[int],          // 止まっていたと分かっている刻み。i は、i から i+1 まで
    hidden: Set[int],         // 止まっていたが、まだ気づいていない刻み
    first: str,               // 初めの申込み。waiting、approved、withdrawn、expired
    endedAt: int,
    knownThen: Set[int],      // 終わった時に分かっていた停止（検査のためだけに持つ）
    next: bool,               // 次の人の申込みが、同じ時間を押さえた
    changed: bool,            // 終わった申込みの答えが変わった（検査のためだけに持つ）
  }
  var s: State
  // 止まっていた間は進まない時計で、期限の来る時刻。
  pure def dueAt(stops: Set[int], extends: bool, capped: bool): int = {
    val reached = REPLY_BY.to(LAST + 1).filter(d => d - stops.filter(i => i < d).size() >= REPLY_BY)
    val due = if (not(extends)) REPLY_BY else if (reached == Set()) LAST + 1 else reached.fold(LAST + 1, (a, b) => if (b < a) b else a)
    if (capped and due > START) START else due
  }
  def due: int = dueAt(s.known, true, true)
  action init = s' = {
    now: 0, open: true, noticed: false, known: Set(), hidden: Set(), first: "waiting", endedAt: 0, knownThen: Set(), next: false, changed: false,
  }
  action tick = all {
    s.now < LAST,
    s' = { ...s, now: s.now + 1, known: if (not(s.open) and s.noticed) s.known.union(Set(s.now)) else s.known,
           hidden: if (not(s.open) and not(s.noticed)) s.hidden.union(Set(s.now)) else s.hidden },
  }
  action stop(noticed: bool): bool = all { s.open, s' = { ...s, open: false, noticed: noticed } }
  action resume = all { not(s.open), s' = { ...s, open: true } }
  // 気づいていなかった停止が、後で分かる。もう終わった申込みは戻さない。
  action learn = all { s.hidden != Set(), s' = { ...s, known: s.known.union(s.hidden), hidden: Set() } }
  action finishBy(kind: str): bool = all { s.first == "waiting", s' = { ...s, first: kind, endedAt: s.now, knownThen: s.known } }
  action approve = all { s.open, s.now < due, finishBy("approved") }
  action withdraw = all { s.open, s.now < due, finishBy("withdrawn") }
  // 止まっていると分かっている間は、期限も延び続けるので、始まりの時刻までは来ない。
  action expire = all { s.now >= due, finishBy("expired") }
  // 期限の来た申込みを終わらせてから、次の人の申込みを受け付ける。
  action applyNext = all { s.open, not(s.next), s.first == "withdrawn" or s.first == "expired", s.now < START, s' = { ...s, next: true } }
  action stutter = s' = s
  action others = {
    nondet noticed = Set(true, false).oneOf()
    any { tick, stop(noticed), resume, withdraw, applyNext, stutter }
  }
  action step = any { others, learn, approve, expire }

  def dueWhenEnded: int = dueAt(s.knownThen, true, true)
  val extendedBeforeExpiry = s.first == "expired" implies s.endedAt >= dueWhenEnded
  val approvedInTime = s.first == "approved" implies s.endedAt < dueWhenEnded
  val beforeStart = s.first == "approved" implies s.endedAt < START
  val oneHolder = not(s.next and (s.first == "waiting" or s.first == "approved"))
  val endedStays = not(s.changed)

  // 前件に届く例
  // 元の期限をはさんで2だけ止まり、延びた期限の直前に承認する。
  run approvedAfterStopTest = init.then(tick).then(tick).then(stop(true)).then(tick).then(tick).then(resume).expect(due == 5).then(approve).expect(s.first == "approved" and s.endedAt == 4)
  // 延びた期限ちょうどの承認は受け付けず、次の人が申し込める。
  run atExtendedDeadlineTest = init.then(stop(true)).then(tick).then(resume).then(tick).then(tick).then(tick).expect(s.now == due).then(expire).then(applyNext).expect(s.next)
  // 期限切れにした後で、止まっていたと分かる。元には戻さない。
  run learnedLateTest = init.then(tick).then(stop(false)).then(tick).then(resume).then(tick).then(expire).then(applyNext).then(learn).expect(s.first == "expired" and due == 4)
  // 始まりの時刻を越えて延ばさない。
  run cappedTest = init.then(stop(true)).then(6.reps(_ => tick)).then(expire).expect(s.first == "expired" and s.endedAt == 6)
}
