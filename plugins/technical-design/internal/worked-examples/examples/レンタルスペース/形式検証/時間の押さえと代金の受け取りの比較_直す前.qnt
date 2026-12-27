// 三つのパターンから、違反を防ぐ条件を外すと何が起きるか。
// 設計の参照先 [どのパターンも満たすこと](../設計パターンの比較.md#どのパターンも満たすこと)
// 性質、前提、捨てたものは「時間の押さえと代金の受け取りの比較.qnt」と同じである。stepAsAgreed は選んだ案のままで、ほかは条件を外した形である。
module hold_patterns_before {
  type Pattern = {
    together: bool,    // 時間を押さえることと手放すことを、申込みの状態と同じトランザクションで確定する
    rechecks: bool,    // 確定する時点の空きで、重なりを拒む（主系の行ロック、範囲の排他制約）
    lease: int,        // 押さえが自然に終わる期限。1 返事の期限、2 代金を待つ期限、3 期限なし
    fixFirst: bool,    // 成立を確定する前に、押さえを期限の無いものに替える
    noted: bool,       // 手放す知らせを、申込みの終わりと同じトランザクションで残す
    numbered: bool,    // 求めと知らせに受け付けた順の番号を付け、番号の順に処理する
    recordFirst: bool, // カード会社に頼む前に、頼むことを残す
    sameNumber: bool,  // カード会社は、同じ番号の頼みを一度しか受け取らない（カード会社の冪等キーと取りやめ）
    waits: bool,       // 代金の答えが来なければ、期限まで尋ね続ける。false なら、失敗とみなしてすぐ戻す
    lateKept: bool,    // 終わった後に受け取れたと分かった代金を、返す義務として残す
  }
  // 一緒に確定する案：一つのデータベースで、時間と申込みを一緒に確定する。
  pure val ONE: Pattern = { together: true, rechecks: true, lease: 3, fixFirst: false, noted: true, numbered: false,
    recordFirst: true, sameNumber: true, waits: true, lateKept: true }
  // 期限付きの案：別の置き場で、時間を期限付きで押さえ、後から申込みを確定する。
  pure val LEASE: Pattern = { ...ONE, together: false, lease: 1, noted: false }
  pure val LEASE_LONG: Pattern = { ...LEASE, lease: 2 }
  pure val LEASE_FIXED: Pattern = { ...LEASE_LONG, fixFirst: true }
  pure val LEASE_ORDERED: Pattern = { ...LEASE_FIXED, noted: true, numbered: true }
  // 段ごとに確定する案：時間、申込み、代金を別々に確定し、失敗したら前の手順を戻す。
  pure val SAGA: Pattern = { ...ONE, together: false, waits: false, lateKept: false }
  pure val SAGA_ASK: Pattern = { ...SAGA, waits: true, lateKept: true }
  pure val SAGA_ORDERED: Pattern = { ...SAGA_ASK, numbered: true }

  type Msg = { n: int, hold: bool, app: str }
  pure val APPS: Set[str] = Set("base", "change", "other")
  pure val ASKS: Set[str] = Set("change", "other")
  pure val ACTIVE: Set[str] = Set("asked", "waiting", "paying", "agreed")
  pure def rival(a: str, b: str): bool = (a == "other") != (b == "other")

  // 申込みの記録
  var status: str -> str           // none、asked 押さえの答え待ち、waiting 返事待ち、paying 代金待ち、agreed 成立、ended 終わり
  var cell: str -> int             // 求めた時間。まだ求めていなければ 0
  var before: str -> Set[str]      // 受け付けた時に、まだ終わっていなかったほかの申込み（検査のためだけに持つ）
  var ordered: Set[str]            // 代金を頼んだと残した申込み
  var heard: Set[str]              // 代金の答えを残した申込み
  var duty: Set[str]               // 全額を返す義務
  var sent: Set[Msg]               // 残した求めと知らせ。消えずに、何度でも届きうる
  var last: int                    // 最後に付けた番号
  var memory: Set[str]             // 残さずに、これから手放そうとしている申込み。止まると忘れる
  var saw: Set[str]                // 空いていると読んだ申込み
  // 時間の記録
  var holds: Set[str]
  var until: str -> int            // 押さえの期限
  var done: int                    // 処理し終えた番号
  var answer: str -> str           // none、yes、no
  // カード会社
  var card: str -> str             // none、taken、failed、returned
  var times: str -> int            // 受け取った回数
  // 期限
  var phase: str -> int
  // 検査のためだけに持つ
  var unfair: bool
  var early: bool                  // 代金が分からないまま、期限の前に終わらせた

  action init = all {
    status' = Map("base" -> "agreed", "change" -> "none", "other" -> "none"), cell' = Map("base" -> 1, "change" -> 0, "other" -> 0),
    before' = APPS.mapBy(_ => Set()), ordered' = Set(), heard' = Set(), duty' = Set(), sent' = Set(), last' = 0, memory' = Set(), saw' = Set(),
    holds' = Set("base"), until' = APPS.mapBy(_ => 3), done' = 0, answer' = APPS.mapBy(_ => "none"),
    card' = APPS.mapBy(_ => "none"), times' = APPS.mapBy(_ => 0), phase' = APPS.mapBy(_ => 0), unfair' = false, early' = false,
  }
  action keepCard = all { card' = card, times' = times }
  action keepMoney = all { ordered' = ordered, heard' = heard, duty' = duty }
  action keepAsk = all { cell' = cell, before' = before, saw' = saw }
  action keepNotes = all { sent' = sent, last' = last, memory' = memory }
  action keepSpace = all { holds' = holds, until' = until, done' = done, answer' = answer, unfair' = unfair }

  def live(a: str): bool = holds.contains(a) and phase.get(a) < until.get(a)
  def clash(a: str, c: int, held: Set[str]): Set[str] = held.filter(h => live(h) and rival(h, a) and cell.get(h) == c)

  // 申込みを終わらせた後の、手放し方。
  action letGo(p: Pattern, apps: Set[str]): bool = all {
    holds' = if (p.together) holds.exclude(apps) else holds,
    last' = if (p.numbered) last + apps.size() else last,
    sent' = if (p.together or not(p.noted)) sent else sent.union(apps.map(a => { n: if (p.numbered) last + 1 else 0, hold: false, app: a })),
    memory' = if (p.together or p.noted) memory else memory.union(apps),
    until' = until, done' = done, answer' = answer, unfair' = unfair,
  }
  // 重なりを確かめる読み取り。確定する時に確かめ直さない場合だけに使う。
  action look(p: Pattern, a: str, c: int): bool = all {
    not(p.rechecks), status.get(a) == "none", not(saw.contains(a)), clash(a, c, holds) == Set(), a == "change" implies c == 2,
    saw' = saw.union(Set(a)), cell' = cell.set(a, c), before' = before, status' = status, keepMoney, keepNotes, keepSpace, keepCard, phase' = phase, early' = early,
  }
  // 申込みか変更を受け付ける。期限の来た申込みを先に終わらせる。
  action apply(p: Pattern, a: str, c: int): bool = {
    val lapsed = ASKS.filter(x => x != a and status.get(x) == "waiting" and phase.get(x) >= 1)
    val free = clash(a, c, holds.exclude(if (p.together) lapsed else Set())) == Set()
    val base = last + (if (p.numbered) lapsed.size() else 0)
    all {
      status.get(a) == "none", a == "change" implies (c == 2 and status.get("base") == "agreed"),
      if (p.rechecks) true else saw.contains(a) and cell.get(a) == c,
      status' = APPS.mapBy(x => if (lapsed.contains(x)) "ended" else if (x != a) status.get(x)
        else if (not(p.together)) "asked" else if (free or not(p.rechecks)) "waiting" else "ended"),
      cell' = cell.set(a, c), saw' = saw,
      before' = before.set(a, APPS.filter(x => x != a and not(lapsed.contains(x)) and ACTIVE.contains(status.get(x)))),
      holds' = if (not(p.together)) holds else holds.exclude(lapsed).union(if (free or not(p.rechecks)) Set(a) else Set()),
      last' = if (p.numbered) base + 1 else last,
      sent' = if (p.together) sent else sent.union(Set({ n: if (p.numbered) base + 1 else 0, hold: true, app: a }))
        .union(if (p.noted) lapsed.map(x => { n: if (p.numbered) last + 1 else 0, hold: false, app: x }) else Set()),
      memory' = if (p.together or p.noted) memory else memory.union(lapsed),
      until' = until, done' = done, answer' = answer, unfair' = unfair, keepMoney, keepCard, phase' = phase, early' = early,
    }
  }
  // 時間の側が、押さえる求めか、手放す知らせを処理する。同じ申込みの二度目の求めには、前と同じ答えを返す。
  action handle(p: Pattern, m: Msg): bool = {
    val against = clash(m.app, cell.get(m.app), holds)
    val first = m.hold and answer.get(m.app) == "none"
    all {
      not(p.together), if (p.numbered) m.n == done + 1 else (first or (not(m.hold) and holds.contains(m.app))),
      done' = if (p.numbered) m.n else done,
      holds' = if (not(m.hold)) holds.exclude(Set(m.app)) else if (first and against == Set()) holds.union(Set(m.app)) else holds,
      until' = if (first) until.set(m.app, p.lease) else until,
      answer' = if (first) answer.set(m.app, if (against == Set()) "yes" else "no") else answer,
      unfair' = (unfair or (first and against != Set() and against.intersect(before.get(m.app)) == Set())),
      status' = status, keepAsk, keepMoney, keepNotes, keepCard, phase' = phase, early' = early,
    }
  }
  // 残さなかった手放しを、時間の側へ伝える。
  action freeFromMemory(a: str): bool = all {
    memory.contains(a), memory' = memory.exclude(Set(a)), holds' = holds.exclude(Set(a)), until' = until, done' = done, answer' = answer, unfair' = unfair,
    status' = status, keepAsk, keepMoney, sent' = sent, last' = last, keepCard, phase' = phase, early' = early,
  }
  // 処理が止まり、残していないことを忘れる。
  action crash = all {
    memory != Set(), memory' = Set(), sent' = sent, last' = last, status' = status, keepAsk, keepMoney, keepSpace, keepCard, phase' = phase, early' = early,
  }
  action hearHold(a: str): bool = all {
    status.get(a) == "asked", answer.get(a) != "none", status' = status.set(a, if (answer.get(a) == "yes") "waiting" else "ended"),
    keepAsk, keepMoney, keepNotes, keepSpace, keepCard, phase' = phase, early' = early,
  }
  // 5分待っても、押さえられたかの答えが来ない。
  action giveUpHold(p: Pattern, a: str): bool = all {
    status.get(a) == "asked", status' = status.set(a, "ended"), letGo(p, Set(a)), keepAsk, keepMoney, keepCard, phase' = phase, early' = early,
  }
  // 期限の前に承認か同意を受け付け、代金を頼むと残す。
  action approve(a: str): bool = all {
    status.get(a) == "waiting", phase.get(a) == 0, status' = status.set(a, "paying"), ordered' = ordered.union(Set(a)), heard' = heard, duty' = duty,
    keepAsk, keepNotes, keepSpace, keepCard, phase' = phase, early' = early,
  }
  // 押さえの期限を、代金を待つ期限まで延ばす。
  action extend(a: str): bool = all {
    status.get(a) == "paying", live(a), until.get(a) == 1, until' = until.set(a, 2), holds' = holds, done' = done, answer' = answer, unfair' = unfair,
    status' = status, keepAsk, keepMoney, keepNotes, keepCard, phase' = phase, early' = early,
  }
  // 押さえを、期限の無いものに替える。
  action fix(p: Pattern, a: str): bool = all {
    p.lease < 3, live(a), until.get(a) < 3, if (p.fixFirst) status.get(a) == "paying" and card.get(a) == "taken" else status.get(a) == "agreed",
    until' = until.set(a, 3), holds' = holds, done' = done, answer' = answer, unfair' = unfair,
    status' = status, keepAsk, keepMoney, keepNotes, keepCard, phase' = phase, early' = early,
  }
  action lapse(p: Pattern, a: str): bool = all {
    status.get(a) == "waiting", phase.get(a) >= 1, status' = status.set(a, "ended"), letGo(p, Set(a)), keepAsk, keepMoney, keepCard, phase' = phase, early' = early,
  }
  // 代金の頼みがカード会社に届く。申込みが終わった後に届くことも、もう一度届くこともある。
  action charge(p: Pattern, a: str, ok: bool): bool = all {
    ordered.contains(a) or (not(p.recordFirst) and status.get(a) == "waiting" and phase.get(a) == 0),
    card.get(a) == "none" or (not(p.sameNumber) and card.get(a) == "taken" and times.get(a) < 2),
    card' = card.set(a, if (ok) "taken" else "failed"), times' = if (ok) times.setBy(a, n => n + 1) else times,
    status' = status, keepAsk, keepMoney, keepNotes, keepSpace, phase' = phase, early' = early,
  }
  // 代金の答えを残す。答えは、知らせでも、問い合わせでも分かる。
  action hearMoney(p: Pattern, a: str): bool = {
    val taken = card.get(a) == "taken"
    val paying = status.get(a) == "paying"
    val lost = p.fixFirst and (not(live(a)) or until.get(a) < 3)
    val agrees = taken and paying and not(lost)
    all {
      ordered.contains(a), not(heard.contains(a)), Set("taken", "failed").contains(card.get(a)),
      taken and paying and p.fixFirst implies (until.get(a) == 3 or not(live(a))),
      heard' = heard.union(Set(a)), ordered' = ordered,
      duty' = if (taken and not(agrees) and p.lateKept) duty.union(Set(a)) else duty,
      status' = if (agrees) (if (a == "change") status.set(a, "agreed").set("base", "ended") else status.set(a, "agreed"))
        else if (paying) status.set(a, "ended") else status,
      letGo(p, if (agrees) (if (a == "change") Set("base") else Set()) else if (paying) Set(a) else Set()),
      keepAsk, keepCard, phase' = phase, early' = early,
    }
  }
  // 期限まで待っても答えが来ない。
  action giveUpMoney(p: Pattern, a: str): bool = all {
    p.waits, status.get(a) == "paying", phase.get(a) == 2, not(heard.contains(a)), status' = status.set(a, "ended"), letGo(p, Set(a)),
    keepAsk, keepMoney, keepCard, phase' = phase, early' = early,
  }
  // 答えが来ないことを失敗とみなし、代金を戻すよう頼み、時間も手放す。頼みが届いていなければ、カード会社には戻すものが無い。
  action undo(p: Pattern, a: str): bool = all {
    not(p.waits), status.get(a) == "paying", not(heard.contains(a)), status' = status.set(a, "ended"), letGo(p, Set(a)),
    card' = if (card.get(a) == "taken") card.set(a, "returned") else card, times' = times,
    heard' = heard.union(Set(a)), ordered' = ordered, duty' = duty, early' = (early or phase.get(a) < 2), keepAsk, phase' = phase,
  }
  action tick(a: str): bool = all {
    status.get(a) != "none", phase.get(a) < 2, phase' = phase.setBy(a, n => n + 1),
    status' = status, keepAsk, keepMoney, keepNotes, keepSpace, keepCard, early' = early,
  }
  action stutter = all { status' = status, keepAsk, keepMoney, keepNotes, keepSpace, keepCard, phase' = phase, early' = early }

  action stepOf(p: Pattern): bool = {
    nondet a = ASKS.oneOf()
    nondet b = APPS.oneOf()
    nondet c = Set(1, 2).oneOf()
    any {
      look(p, a, c), apply(p, a, c),
      all { sent != Set(), nondet m = sent.oneOf() handle(p, m) },
      freeFromMemory(b), crash, hearHold(a), giveUpHold(p, a), approve(a), extend(a), fix(p, a), lapse(p, a),
      charge(p, a, true), charge(p, a, false), hearMoney(p, a), giveUpMoney(p, a), undo(p, a), tick(a), stutter,
    }
  }
  action stepOne = stepOf(ONE)
  action stepLeaseOrdered = stepOf(LEASE_ORDERED)
  action stepSagaOrdered = stepOf(SAGA_ORDERED)
  action step = stepAsAgreed
  action stepAsAgreed = stepOne

  // どのパターンにも当てる条件
  def promised(a: str): bool = status.get(a) == "agreed" or (status.get(a) == "paying" and phase.get(a) < 2) or (status.get(a) == "waiting" and phase.get(a) < 1)
  val neverTwoPromised = APPS.forall(a => APPS.forall(b => not(rival(a, b) and promised(a) and promised(b) and cell.get(a) == cell.get(b))))
  val heldWhilePromised = not(early) and APPS.forall(a => promised(a) implies live(a))
  val moneyHasPlace = ASKS.forall(a => card.get(a) == "taken" implies
    (Set("agreed", "waiting").contains(status.get(a)) or duty.contains(a) or (ordered.contains(a) and not(heard.contains(a)))))
  val neverRefusedForEnded = not(unfair)
  val chargedOnce = ASKS.forall(a => times.get(a) <= 1)

  // 一緒に確定する案：読んだ時の空きのまま確定する。
  action stepOneNoRecheck = stepOf({ ...ONE, rechecks: false })
  // 一緒に確定する案：頼むと残す前に、カード会社に頼む。
  action stepOneCallFirst = stepOf({ ...ONE, recordFirst: false })
  // 一緒に確定する案：答えが来ないことを失敗とみなし、すぐに戻す。
  action stepOneNoWait = stepOf({ ...ONE, waits: false })
  // 一緒に確定する案：終わった後に受け取れたと分かった代金を、残さない。
  action stepOneDropLate = stepOf({ ...ONE, lateKept: false })
  // 一緒に確定する案：カード会社が、同じ冪等キーの頼みを、別の頼みとして受け取る。
  action stepOneNewNumber = stepOf({ ...ONE, sameNumber: false })
  // 期限付きの案：返事の期限まで押さえ、承認の後に延ばす。
  action stepLease = stepOf(LEASE)
  // 期限付きの案：初めから、代金を待つ期限まで押さえる。
  action stepLeaseLong = stepOf(LEASE_LONG)
  // 期限付きの案：加えて、成立を残す前に、期限の無い押さえに替える。
  action stepLeaseFixed = stepOf(LEASE_FIXED)
  // 段ごとに確定する案：答えが来ないことを失敗とみなし、前の段を戻す。
  action stepSaga = stepOf(SAGA)
  // 段ごとに確定する案：答えを尋ね続け、終わった後に受け取れた代金も残す。
  action stepSagaAsk = stepOf(SAGA_ASK)
}
