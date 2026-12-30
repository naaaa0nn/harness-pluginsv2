// 確かめること：権限を終わらせた後に、その権限の操作が確定しないか。終わるまでは、正しい利用者が使えるか。
// 守りを off に入れて外し、どれが何に効いているかを見る。init は、すべての外し方から始まる。
// 三つの module は別の問いである。--main で選ぶ。時刻は 0 から数え、一歩で 1 進む。

// 緊急用の権限を、承認された期限の後か、外した後に使えないか。
// 省いたこと：だれが承認できるか（関係だけで決まるので、Alloy で確かめる）。
module emergency {
  type Guard =
    | Expiry          // 権限に期限を付け、戻し忘れても切れる
    | CheckAtCommit   // 操作を確定する時に、今の権限を見る。発行済みのセッションだけで通さない
    | ApprovedExtend  // 期限を延ばすには、新しい承認が要る
  type State = {
    now: int, open: bool, held: bool,
    until: int,      // 仕組みが見る期限
    approved: int,   // 承認された期限
    session: bool, extended: bool, used: bool, usedLate: bool, usedAfter: bool,
  }
  pure val guards = Set(Expiry, CheckAtCommit, ApprovedExtend)
  pure val LAST = 5
  var off: Set[Guard]
  var s: State
  pure val fresh = { now: 0, open: true, held: false, until: 0, approved: 0, session: false,
    extended: false, used: false, usedLate: false, usedAfter: false }

  action init = { nondet removed = guards.powerset().oneOf() all { off' = removed, s' = fresh } }
  action designed = all { off' = Set(), s' = fresh }
  action become(t: State): bool = all { off' = off, s' = t }

  def valid: bool = s.held and (Expiry.in(off) or s.now < s.until)
  action tick = all { s.now < LAST, become(s.with("now", s.now + 1)) }
  action grant = all { s.open, not(s.held), s.approved == 0,
    become(s.with("held", true).with("until", s.now + 2).with("approved", s.now + 2)) }
  action login = all { valid, not(s.session), become(s.with("session", true)) }
  action extend = all { valid, s.open, not(s.extended),
    become(s.with("until", s.until + 1).with("extended", true)
      .with("approved", if (ApprovedExtend.in(off)) s.approved else s.approved + 1)) }
  // 対応を終える。権限は外すが、発行済みのセッションは残る。
  action finish = all { s.open, become(s.with("open", false).with("held", false)) }
  // 対応を終えたが、権限を戻し忘れる。期限が切れるまでは残る。
  action finishForgotten = all { s.open, s.approved > 0, become(s.with("open", false)) }
  action use = all { s.session, CheckAtCommit.in(off) or valid,
    become(s.with("used", true).with("usedLate", s.usedLate or s.now >= s.approved or not(s.held))
      .with("usedAfter", s.usedAfter or not(s.open))) }
  action stutter = become(s)
  action step = any { tick, grant, login, extend, finish, finishForgotten, use, stutter }

  val notUsedLate = not(s.usedLate)
  val asDesigned = off == Set() implies notUsedLate
  val offExpiry = off == Set(Expiry) implies notUsedLate
  val offCheckAtCommit = off == Set(CheckAtCommit) implies notUsedLate
  val offApprovedExtend = off == Set(ApprovedExtend) implies notUsedLate
  // 戻し忘れると、対応が終わった後も、期限までは使える。残る損失なので、反例が出る。
  val notUsedAfterFinish = off == Set() implies not(s.usedAfter)

  // 空虚な合格でない：期限の内なら使え、承認を得て延ばせば、延ばした分も使える
  run usableTest = designed.then(grant).then(login).then(tick).then(use).expect(s.used and notUsedLate)
  run extendedTest = designed.then(grant).then(login).then(extend).then(tick).then(tick).then(use)
    .expect(s.now == 2 and s.used and notUsedLate)
  run expiredTest = designed.then(grant).then(login).then(finishForgotten).then(tick).then(tick).then(use).fail()
}

// 権限を外すと決めてから、決めた猶予を過ぎた後に、その権限の操作が確定しないか。
// 前提：外したことは、猶予の内に、接続の切断と許可の判定へ届く。
module revocation {
  type Guard =
    | ShortToken    // トークンの寿命を、猶予より長くしない
    | StopReissue   // 外した後は、トークンを発行し直さない
    | CutConnection // 開いたままの接続を、猶予の内に切る
    | RecheckJob    // 受け付けておいた処理は、実行する時に権限を見直す
  type State = { now: int, revokedAt: int, tokenUntil: int, connected: bool, queued: bool, used: Set[str], usedLate: bool }
  pure val guards = Set(ShortToken, StopReissue, CutConnection, RecheckJob)
  pure val LAST = 5
  pure val GRACE = 1
  var off: Set[Guard]
  var s: State
  pure val fresh = { now: 0, revokedAt: -1, tokenUntil: -1, connected: false, queued: false, used: Set(), usedLate: false }

  action init = { nondet removed = guards.powerset().oneOf() all { off' = removed, s' = fresh } }
  action designed = all { off' = Set(), s' = fresh }
  action become(t: State): bool = all { off' = off, s' = t }

  def revoked: bool = s.revokedAt >= 0
  def late: bool = revoked and s.now > s.revokedAt + GRACE
  action commit(path: str): bool =
    become(s.with("used", s.used.union(Set(path))).with("usedLate", s.usedLate or late)
      .with("queued", if (path == "job") false else s.queued))

  action tick = all { s.now < LAST, become(s.with("now", s.now + 1)) }
  // トークンは、この時刻まで通る。検証する側は、外されたかを見ない。
  action issue = all { StopReissue.in(off) or not(revoked),
    become(s.with("tokenUntil", s.now + (if (ShortToken.in(off)) 3 else GRACE))) }
  action connect = all { not(revoked), become(s.with("connected", true)) }
  action enqueue = all { not(revoked), become(s.with("queued", true)) }
  action revoke = all { not(revoked), become(s.with("revokedAt", s.now)) }
  action useToken = all { s.now <= s.tokenUntil, commit("token") }
  action useConnection = all { s.connected, CutConnection.in(off) or not(late), commit("connection") }
  action runJob = all { s.queued, RecheckJob.in(off) or not(revoked), commit("job") }
  action stutter = become(s)
  action step = any { tick, issue, connect, enqueue, revoke, useToken, useConnection, runJob, stutter }

  val notUsedLate = not(s.usedLate)
  val asDesigned = off == Set() implies notUsedLate
  val offShortToken = off == Set(ShortToken) implies notUsedLate
  val offStopReissue = off == Set(StopReissue) implies notUsedLate
  val offCutConnection = off == Set(CutConnection) implies notUsedLate
  val offRecheckJob = off == Set(RecheckJob) implies notUsedLate

  // 空虚な合格でない：外す前は、三つの経路のどれでも使える
  run usableTest = designed.then(issue).then(connect).then(enqueue).then(useToken).then(useConnection).then(runJob)
    .expect(s.used == Set("token", "connection", "job"))
  // 猶予の内は、外した後も通る
  run graceTest = designed.then(issue).then(revoke).then(tick).then(useToken).expect(s.used == Set("token") and notUsedLate)
}

// 鍵を交換する間、正しい利用者が締め出されず、交換が終わったら旧い鍵が使えないか。
module rotation {
  type Guard =
    | AddFirst   // 新しい鍵を受け付けてから、使う側を切り替える
    | WaitAll    // 使う側が全員切り替わるまで、旧い鍵を止めない
    | StopOld    // 旧い鍵を止めるまで、交換を終えたことにしない
    | Resume     // 途中で止まっても、続きから再開する
  type State = { accepted: Set[str], using: int -> str, running: bool, done: bool, crashParity: bool }
  pure val guards = Set(AddFirst, WaitAll, StopOld, Resume)
  pure val users = Set(1, 2)
  var off: Set[Guard]
  var s: State
  pure val fresh = { accepted: Set("old"), using: users.mapBy(_ => "old"), running: true, done: false, crashParity: false }

  action init = { nondet removed = guards.powerset().oneOf() all { off' = removed, s' = fresh } }
  action designed = all { off' = Set(), s' = fresh }
  action become(t: State): bool = all { off' = off, s' = t }

  def allSwitched: bool = users.forall(u => s.using.get(u) == "new")
  action addNew = all { s.running, not("new".in(s.accepted)), become(s.with("accepted", s.accepted.union(Set("new")))) }
  action switch(u: int): bool = all { s.running, s.using.get(u) == "old", AddFirst.in(off) or "new".in(s.accepted),
    become(s.with("using", s.using.set(u, "new"))) }
  action stopOld = all { s.running, "old".in(s.accepted), "new".in(s.accepted), WaitAll.in(off) or allSwitched,
    become(s.with("accepted", s.accepted.exclude(Set("old")))) }
  action finish = all { s.running, not(s.done), "new".in(s.accepted), allSwitched,
    StopOld.in(off) or not("old".in(s.accepted)), become(s.with("done", true).with("running", false)) }
  action crash = all { s.running, become(s.with("running", false).with("crashParity", not(s.crashParity))) }
  action resume = all { not(s.running), not(s.done), not(Resume.in(off)), become(s.with("running", true)) }
  action stutter = become(s)
  action step = any { addNew, switch(1), switch(2), stopOld, finish, crash, resume, stutter }

  // 使う側が今持つ鍵は、いつも受け付けられる
  val noLockout = users.forall(u => s.using.get(u).in(s.accepted))
  val oldIsDead = s.done implies not("old".in(s.accepted))
  val ok = noLockout and oldIsDead
  val asDesigned = off == Set() implies ok
  val offAddFirst = off == Set(AddFirst) implies ok
  val offWaitAll = off == Set(WaitAll) implies ok
  val offStopOld = off == Set(StopOld) implies ok
  // 再開しないことは、途中の状態だけを見る性質では見つからない
  val offResume = off == Set(Resume) implies ok
  // 障害が有限回なら、交換はいつか終わる。停止したままの実行も検査に含める。
  // 停止のたびに反転した値が、いずれ変化しなくなる。
  temporal finiteCrashes = eventually(always(s.crashParity)) or eventually(always(not(s.crashParity)))
  temporal finishes = (off == Set() and finiteCrashes and fair) implies eventually(s.done)
  temporal finishesWithoutResume = (off == Set(Resume) and finiteCrashes and fair) implies eventually(s.done)
  temporal fair = and { weakFair(addNew, s), weakFair(switch(1), s), weakFair(switch(2), s),
    weakFair(stopOld, s), weakFair(finish, s), weakFair(resume, s) }

  // 空虚な合格でない：途中で止まっても再開し、最後まで進む
  run finishedTest = designed.then(addNew).then(switch(1)).then(crash).then(resume).then(switch(2)).then(stopOld).then(finish)
    .expect(s.done and s.accepted == Set("new"))
  action withoutResume = all { off' = Set(Resume), s' = fresh }
  run stoppedTest = withoutResume.then(addNew).then(crash).then(stutter)
    .expect(not(s.running) and not(s.done) and s.crashParity)
}
