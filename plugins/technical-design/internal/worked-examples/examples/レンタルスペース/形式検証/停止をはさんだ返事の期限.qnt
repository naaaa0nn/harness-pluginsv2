// 受け付けが止まっている間に返事の期限が来るとき、いつ期限切れにすれば、延びるはずの期限を失わないか。
// 性質と、もとになる業務の決まり：
//   deadlineKept   RULE-9「受け付けが止まっていた長さだけ延ばす」
//   notPastStart   RULE-9「始まりの時刻は越えない」
//
// 場面：一つの申込みが返事を待つ。予約サービスは、動いている間、受け付けられる印を残す。印が途切れた後に印を残すとき、途切れた間を停止として一緒に残す。
// 失敗：予約サービスが止まる。裏の処理は動き続け、止まっている間も、再び始まってから印が残るまでの間も、期限の来た申込みを探す。
// 時刻は整数で表す。印は1刻みごとに残せ、2刻み以上あけば途切れたとみなす。
// 捨てたもの：2刻みより短い停止、外からの経路だけの停止、断り、取り下げ、代金。
//
//   quint verify "停止をはさんだ返事の期限.qnt" --backend=tlc --step=step --invariants deadlineKept notPastStart → 違反なし。延びた期限より後の印が残ってから、期限切れにする
//   quint verify "停止をはさんだ返事の期限.qnt" --backend=tlc --step=stepNoWait --invariants deadlineKept
//     → 違反。印を待たずに、残っている停止だけで期限を求める。
//   quint verify "停止をはさんだ返事の期限.qnt" --backend=tlc --step=stepNoExtend --invariants deadlineKept
//     → 違反。初めに決めた期限のまま、期限切れにする。
//   quint verify "停止をはさんだ返事の期限.qnt" --backend=tlc --step=stepNoCap --invariants notPastStart
//     → 違反。始まりの時刻を越えて延ばす。
//   quint test "停止をはさんだ返事の期限.qnt" → 延びた期限までに承認する例と、期限切れになる例
module replyDeadline {
  type Plan = { waits: bool, extends: bool, caps: bool }
  pure val CHOSEN: Plan = { waits: true, extends: true, caps: true }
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

  // 止まっていた間は進まない時計で、期限の来る時刻。
  pure def dueAt(stops: Set[int], capped: bool): int = {
    val reached = REPLY_BY.to(LAST + 1).filter(d => d - stops.filter(i => i < d).size() >= REPLY_BY)
    val due = if (reached == Set()) LAST + 1 else reached.fold(LAST + 1, (a, b) => if (b < a) b else a)
    if (capped and due > START) START else due
  }
  def due(p: Plan): int = if (p.extends) dueAt(found, p.caps) else REPLY_BY

  action init = all { now' = 0, up' = true, since' = 0, stopped' = Set(), mark' = 0, found' = Set(), ended' = "", endedAt' = 0 }
  action tick = all {
    now < LAST, now' = now + 1, stopped' = if (up) stopped else stopped.union(Set(now)),
    up' = up, since' = since, mark' = mark, found' = found, ended' = ended, endedAt' = endedAt,
  }
  action stop = all {
    up, up' = false, since' = now,
    now' = now, stopped' = stopped, mark' = mark, found' = found, ended' = ended, endedAt' = endedAt,
  }
  action resume = all {
    not(up), now - since >= 2, up' = true,
    now' = now, since' = since, stopped' = stopped, mark' = mark, found' = found, ended' = ended, endedAt' = endedAt,
  }
  // 途切れていれば、停止と新しい印を一緒に残す。
  action leaveMark = all {
    up, mark' = now, found' = if (now - mark >= 2) found.union(mark.to(now - 1)) else found,
    now' = now, up' = up, since' = since, stopped' = stopped, ended' = ended, endedAt' = endedAt,
  }
  // 途切れていれば、先に印を残してから判定する。
  action approve(p: Plan): bool = all {
    up, ended == "", now - mark < 2, now <= due(p), ended' = "approved", endedAt' = now,
    now' = now, up' = up, since' = since, stopped' = stopped, mark' = mark, found' = found,
  }
  // 裏の処理は、予約サービスが止まっていても動く。
  action expire(p: Plan): bool = all {
    ended == "", now > due(p), p.waits implies mark >= due(p), ended' = "expired", endedAt' = now,
    now' = now, up' = up, since' = since, stopped' = stopped, mark' = mark, found' = found,
  }
  action stutter = all { now' = now, up' = up, since' = since, stopped' = stopped, mark' = mark, found' = found, ended' = ended, endedAt' = endedAt }
  action stepOf(p: Plan): bool = any { tick, stop, resume, leaveMark, approve(p), expire(p), stutter }
  action step = stepOf(CHOSEN)
  action stepNoWait = stepOf({ ...CHOSEN, waits: false })
  action stepNoExtend = stepOf({ ...CHOSEN, extends: false })
  action stepNoCap = stepOf({ ...CHOSEN, caps: false })

  val deadlineKept = ended == "expired" implies endedAt > dueAt(stopped, true)
  val notPastStart = ended == "approved" implies endedAt <= START

  // 期限をはさんで止まり、延びた期限までに承認する。
  run approvedAfterStopTest =
    init.then(tick).then(leaveMark).then(tick).then(leaveMark).then(stop).then(tick).then(tick).then(resume).then(leaveMark)
      .expect(due(CHOSEN) == 5).then(tick).then(approve(CHOSEN)).expect(ended == "approved" and endedAt == 5)
  // 止まっている間も、再び始まって印が残るまでも、期限切れにしない。
  run heldWhileStoppedTest =
    init.then(tick).then(leaveMark).then(tick).then(leaveMark).then(stop).then(tick).then(tick).then(resume).then(expire(CHOSEN)).fail()
  run expiredTest =
    init.then(tick).then(leaveMark).then(tick).then(leaveMark).then(tick).then(leaveMark).then(tick).then(expire(CHOSEN)).expect(ended == "expired")
  run expiredAtStartTest =
    init.then(tick).then(leaveMark).then(tick).then(leaveMark).then(stop).then(6.reps(_ => tick)).then(resume).then(leaveMark).then(expire(CHOSEN)).expect(ended == "expired" and endedAt == 8)
}
