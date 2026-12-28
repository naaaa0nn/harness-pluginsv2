// 二つの画面からの振込の記録、取消し、時刻の進みがどの順に重なっても、返す額と返してもらう額が正しいかを調べる。
// 検証する資料：立替の返済の抽象モデル。注記の I、A、O は、その資料の記号である。
// 立替は一件で、額は1とする。時刻は0から3まで進む。返す期限は時刻1の終わりで、時刻2から期限を過ぎる。
module transfer_and_cancel {
  type Transfer = { at: int, full: bool }
  // 画面が、記録を送ってから答えを待つ間。at は送った振込の時刻。sawNone は、記録が無いと読んだか。sawLive は、取り消されていないと読んだか。
  type Entry = { busy: bool, at: int, sawNone: bool, sawLive: bool }
  pure val SCREENS: Set[int] = Set(1, 2)
  pure val LAST: int = 3
  pure val DEADLINE: int = 1
  pure val IDLE: Entry = { busy: false, at: 0, sawNone: false, sawLive: false }

  var now: int
  var approvedAt: int            // 認めた時刻。まだなら -1。取り消しても残る
  var cancelledAt: int           // 取り消した時刻。まだなら -1
  var rows: List[Transfer]       // 残った振込の記録
  var screens: int -> Entry
  // ここから下は、検査のためだけに持つ。
  var vanished: bool             // 振込の記録も取消しも無いのに、返す額が減ったことがある
  var lost: bool                 // 残った記録が、消えたか変わったことがある
  var stranger: bool             // 事業主でない人が記録したことがある
  var needless: bool             // 条件がそろっているのに断ったことがある
  var careless: bool             // 条件が欠けているのに受けたことがある

  // ---- 導く値 ----
  val approved: bool = approvedAt != -1
  val live: bool = approved and cancelledAt == -1
  def owed(off: str, t: int): int = if (live and rows.length() == 0 and not(off == "dropOverdue" and t > DEADLINE)) 1 else 0
  val back: int = if (cancelledAt != -1 and rows.length() > 0) 1 else 0

  action init = all {
    now' = 0, approvedAt' = -1, cancelledAt' = -1, rows' = [], screens' = SCREENS.mapBy(_ => IDLE),
    vanished' = false, lost' = false, stranger' = false, needless' = false, careless' = false,
  }
  action keepChecks = all { lost' = lost, stranger' = stranger, needless' = needless, careless' = careless }
  action keepRest = all { screens' = screens, rows' = rows, keepChecks }

  // 認めることと取り消すことは、申請と承認の業務が決める。
  action approve = all { not(approved), approvedAt' = now, now' = now, cancelledAt' = cancelledAt, vanished' = vanished, keepRest }
  action cancel(off: str): bool = all {
    live, cancelledAt' = now, rows' = if (off == "eraseOnCancel") [] else rows, lost' = (lost or (off == "eraseOnCancel" and rows != [])),
    now' = now, approvedAt' = approvedAt, screens' = screens, vanished' = vanished, stranger' = stranger, needless' = needless, careless' = careless,
  }
  action tick(off: str): bool = all {
    now < LAST, now' = now + 1, vanished' = (vanished or owed(off, now + 1) < owed(off, now)),
    approvedAt' = approvedAt, cancelledAt' = cancelledAt, keepRest,
  }
  // 事業主が、振り込んだ時刻を入れて送る。まだ来ていない時刻を入れることもある。
  action begin(w: int, at: int): bool = all {
    not(screens.get(w).busy),
    screens' = screens.set(w, { busy: true, at: at, sawNone: rows.length() == 0, sawLive: cancelledAt == -1 }),
    now' = now, approvedAt' = approvedAt, cancelledAt' = cancelledAt, rows' = rows, vanished' = vanished, keepChecks,
  }
  // O1 の事前条件。off に渡した名前の条件だけを、確かめない。
  def mayRecord(off: str, e: Entry, boss: bool, full: bool): bool = and {
    off == "byOther" or boss,
    off == "notApproved" or approved,
    if (off == "asRead") e.sawNone else rows.length() == 0,
    off == "part" or full,
    off == "future" or e.at <= now,
    if (off == "anyTransfer") true
    else if (off == "cancelAsRead") e.sawLive or e.at <= cancelledAt
    else if (off == "refuseCancelled") cancelledAt == -1
    else cancelledAt == -1 or e.at <= cancelledAt,
    off != "refuseLate" or e.at <= DEADLINE,
    off != "refuseEarly" or e.at >= approvedAt,
  }
  action record(off: str, w: int, boss: bool, full: bool): bool = {
    val e = screens.get(w)
    val ok = mayRecord(off, e, boss, full)
    // 受けるべき場面か。mayRecord を使わず、場合を分けて書き直す。
    val must = boss and full and rows == [] and Set(0, 1, 2, 3).exists(t => t == e.at and not(t > now) and (live or (cancelledAt != -1 and not(t > cancelledAt))))
    val after = if (not(ok)) rows else rows.append({ at: e.at, full: full })
    all {
      e.busy, screens' = screens.set(w, IDLE), rows' = after,
      lost' = (lost or (rows.length() > 0 and (after.length() == 0 or after[0] != rows[0]))),
      stranger' = (stranger or (ok and not(boss))),
      needless' = (needless or (must and not(ok))),
      careless' = (careless or (ok and not(must))),
      now' = now, approvedAt' = approvedAt, cancelledAt' = cancelledAt, vanished' = vanished,
    }
  }
  action stutter = all { now' = now, approvedAt' = approvedAt, cancelledAt' = cancelledAt, vanished' = vanished, keepRest }

  action plan(off: str): bool = {
    nondet w = SCREENS.oneOf()
    nondet at = 0.to(LAST).oneOf()
    nondet boss = Set(true, false).oneOf()
    nondet full = Set(true, false).oneOf()     // この立替一件の全額か。一部の振込と、まとめた振込は偽である
    any { approve, cancel(off), tick(off), begin(w, at), record(off, w, boss, full), stutter }
  }
  // 今の決まり：どの条件も外さない。
  action step = plan("")

  // I1 一件の立替の振込の記録は、一つまでである。
  val onlyOnce = rows.length() <= 1
  // I2 振込を記録した立替は、認めたことがある。
  val approvedFirst = rows.length() > 0 implies approved
  // I3 記録した振込は、その立替の全額である。
  val fullAmount = rows.indices().forall(i => rows[i].full)
  // I4 振り込んだ時刻は、今より後ではない。
  val notFuture = rows.indices().forall(i => rows[i].at <= now)
  // I5 取り消した立替の振込は、取り消した時か、それより前である。
  val beforeCancel = cancelledAt != -1 implies rows.indices().forall(i => rows[i].at <= cancelledAt)
  // I6 返す額は、振込の記録か取消しのほかでは減らない。
  val owedStays = not(vanished)
  // I7 残った振込の記録は、消えず、変わらない。だから、返してもらう額も残る。
  val recordStays = not(lost)
  // I8 振込を記録したのは、事業主である。
  val onlyByBoss = not(stranger)
  // A1 条件がそろえば断らない。A2 条件が欠ければ受けない。
  val refusedOnlyWhenUnmet = not(needless)
  val acceptedOnlyWhenMet = not(careless)

  // 期限を過ぎてから振り込んで記録する。返す額が無くなる。
  run lateTransferTest = init.then(approve).then(tick("")).then(tick("")).expect(owed("", now) == 1)
    .then(begin(1, 2)).then(record("", 1, true, true)).expect(owed("", now) == 0 and back == 0 and rows.length() == 1)
  // 認める前に振り込み、認めた後で記録する。返す額が無くなる。
  run transferBeforeApprovalTest = init.then(tick("")).then(approve).then(begin(1, 0)).then(record("", 1, true, true))
    .expect(approvedAt == 1 and rows == [{ at: 0, full: true }] and owed("", now) == 0)
  // 認める前に振り込み、記録も送る。認めていないので断る。
  run recordBeforeApprovalTest = init.then(begin(1, 0)).then(record("", 1, true, true)).expect(rows == [])
  // 返した後で取り消す。返した額が、返してもらう額になる。
  run cancelAfterRecordTest = init.then(approve).then(begin(1, 0)).then(record("", 1, true, true)).then(cancel("")).expect(owed("", now) == 0 and back == 1)
  // 二つの画面が、どちらも記録は無いと読む。一つだけ残る。
  run bothRecordTest = init.then(approve).then(begin(1, 0)).then(begin(2, 0)).then(record("", 1, true, true)).then(record("", 2, true, true)).expect(rows.length() == 1)
  // 記録の答えを待つ間に取り消される。取消しと同じ時刻の振込は残る。
  run cancelBeforeRecordTest = init.then(approve).then(begin(1, 0)).then(cancel("")).then(record("", 1, true, true)).expect(back == 1)
  // 取り消した後の振込は、記録できない。
  run transferAfterCancelTest = init.then(approve).then(cancel("")).then(tick("")).then(begin(1, 1)).then(record("", 1, true, true)).expect(rows == [] and back == 0)
}
