// 受け付けが止まって返事の期限が延びるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「停止で延びる返事の期限.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module extended_deadline_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = any { others, learn, approve, expire }

  def dueWhenEnded: int = dueAt(s.knownThen, true, true)
  val extendedBeforeExpiry = s.first == "expired" implies s.endedAt >= dueWhenEnded
  val approvedInTime = s.first == "approved" implies s.endedAt < dueWhenEnded
  val beforeStart = s.first == "approved" implies s.endedAt < START
  val oneHolder = not(s.next and (s.first == "waiting" or s.first == "approved"))
  val endedStays = not(s.changed)

  // 止まっていても、期限を延ばさない。
  action stepNoExtension = any { others, learn, approve, all { s.now >= dueAt(s.known, false, true), finishBy("expired") } }
  // 延びた期限ちょうどの承認も受け付ける。
  action stepAtDeadline = any { others, learn, all { s.open, s.now <= due, finishBy("approved") }, expire }
  // 始まりの時刻を越えて延ばす。
  action stepPastStart = any { others, learn, all { s.open, s.now < dueAt(s.known, true, false), finishBy("approved") }, all { s.now >= dueAt(s.known, true, false), finishBy("expired") } }
  // 期限切れにした後で止まっていたと分かれば、返事を待つ状態に戻す。
  action learnAndRevive = all {
    s.hidden != Set(), val t = { ...s, known: s.known.union(s.hidden), hidden: Set() }
    s' = if (s.first == "expired") { ...t, first: "waiting", changed: true } else t,
  }
  action stepRevive = any { others, learnAndRevive, approve, expire }
}
