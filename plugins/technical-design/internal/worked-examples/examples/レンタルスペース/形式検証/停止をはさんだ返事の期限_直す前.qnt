// 停止をはさんだ返事の期限の手順から、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「停止をはさんだ返事の期限.qnt」と同じである。stepAsAgreed は今の手順のままで、ほかは条件を一つずつ外した形である。
module replyDeadline_before {
  type Plan = { waits: bool, extends: bool, caps: bool, marksFirst: bool }
  pure val CHOSEN: Plan = { waits: true, extends: true, caps: true, marksFirst: true }
  pure val REPLY_BY = 3
  pure val START = 7
  pure val LAST = 10

  var now: int
  var up: bool            // 予約サービスが受け付けられる
  var since: int          // 最後に止まった時刻
  var stopped: Set[int]   // 実際に止まっていた刻み。i は、i から i+1 までの間
  var mark: int           // 最後の印の時刻
  var found: Set[int]     // 停止として残した刻み
  var ended: str          // "" は、まだ終わっていない
  var endedAt: int
  var refusedAt: int      // 期限を過ぎたとして、承認を断った時刻。-1 は、断っていない

  // 止まっていた間は進まない時計で、期限の来る時刻。
  pure def dueAt(stops: Set[int], capped: bool): int = {
    val reached = REPLY_BY.to(LAST + 1).filter(d => d - stops.filter(i => i < d).size() >= REPLY_BY)
    val due = if (reached == Set()) LAST + 1 else reached.fold(LAST + 1, (a, b) => if (b < a) b else a)
    if (capped and due > START) START else due
  }
  def due(p: Plan): int = if (p.extends) dueAt(found, p.caps) else REPLY_BY

  action init = all { now' = 0, up' = true, since' = 0, stopped' = Set(), mark' = 0, found' = Set(), ended' = "", endedAt' = 0, refusedAt' = -1 }
  action tick = all {
    now < LAST, now' = now + 1, stopped' = if (up) stopped else stopped.union(Set(now)),
    up' = up, since' = since, mark' = mark, found' = found, ended' = ended, endedAt' = endedAt, refusedAt' = refusedAt,
  }
  action stop = all {
    up, up' = false, since' = now,
    now' = now, stopped' = stopped, mark' = mark, found' = found, ended' = ended, endedAt' = endedAt, refusedAt' = refusedAt,
  }
  action resume = all {
    not(up), now - since >= 2, up' = true,
    now' = now, since' = since, stopped' = stopped, mark' = mark, found' = found, ended' = ended, endedAt' = endedAt, refusedAt' = refusedAt,
  }
  // 途切れていれば、停止と新しい印を一緒に残す。
  action leaveMark = all {
    up, mark' = now, found' = if (now - mark >= 2) found.union(mark.to(now - 1)) else found,
    now' = now, up' = up, since' = since, stopped' = stopped, ended' = ended, endedAt' = endedAt, refusedAt' = refusedAt,
  }
  // 途切れていれば、先に印を残してから判定する。
  action approve(p: Plan): bool = all {
    up, ended == "", p.marksFirst implies now - mark < 2, now < due(p), ended' = "approved", endedAt' = now, refusedAt' = refusedAt,
    now' = now, up' = up, since' = since, stopped' = stopped, mark' = mark, found' = found,
  }
  // 期限を過ぎたとして、承認を断る。
  action refuse(p: Plan): bool = all {
    up, ended == "", refusedAt < 0, p.marksFirst implies now - mark < 2, now >= due(p), refusedAt' = now, ended' = ended, endedAt' = endedAt,
    now' = now, up' = up, since' = since, stopped' = stopped, mark' = mark, found' = found,
  }
  // 裏の処理は、予約サービスが止まっていても動く。
  action expire(p: Plan): bool = all {
    ended == "", now >= due(p), p.waits implies mark >= due(p), ended' = "expired", endedAt' = now, refusedAt' = refusedAt,
    now' = now, up' = up, since' = since, stopped' = stopped, mark' = mark, found' = found,
  }
  action stutter = all { now' = now, up' = up, since' = since, stopped' = stopped, mark' = mark, found' = found, ended' = ended, endedAt' = endedAt, refusedAt' = refusedAt }
  action stepOf(p: Plan): bool = any { tick, stop, resume, leaveMark, approve(p), refuse(p), expire(p), stutter }
  action step = stepAsAgreed
  action stepAsAgreed = stepOf(CHOSEN)

  val deadlineKept = ended == "expired" implies endedAt >= dueAt(stopped, true)
  val notPastStart = ended == "approved" implies endedAt < START
  // 期限ちょうどに受け付けた承認は、期限切れである。印が途切れていた間は、動いていても、止まっていたものとして延ばす。
  val neverApprovedLate = ended == "approved" implies endedAt < dueAt(stopped.union(found), true)

  val neverRefusedInTime = refusedAt >= 0 implies refusedAt >= dueAt(stopped, true)

  // 期限ちょうどに受け付けた承認も、通す。
  action stepAcceptAtDeadline = any { stepOf(CHOSEN), all {
    up, ended == "", now - mark < 2, now == due(CHOSEN), ended' = "approved", endedAt' = now, refusedAt' = refusedAt,
    now' = now, up' = up, since' = since, stopped' = stopped, mark' = mark, found' = found,
  } }
  // 期限より後の印を待たずに、残っている停止だけで期限切れにする。
  action stepNoWait = stepOf({ ...CHOSEN, waits: false })
  // 初めに決めた期限を延ばさない。
  action stepNoExtend = stepOf({ ...CHOSEN, extends: false })
  // 始まりの時刻を越えて延ばす。
  action stepNoCap = stepOf({ ...CHOSEN, caps: false })
  // 再び始まった後、印を残す前に、届いた承認を判定する。
  action stepJudgeFirst = stepOf({ ...CHOSEN, marksFirst: false })
}
