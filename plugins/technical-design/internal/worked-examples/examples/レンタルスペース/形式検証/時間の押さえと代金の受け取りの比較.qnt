// 時間を押さえてから代金を受け取るまでを、どこで、何回に分けて確定するか。三つのパターンに、同じ条件と同じ失敗を当てて比べる。
// 条件（どのパターンも同じ性質で判定する）と、もとになる業務の決まり：
//   neverTwoPromised      貸し出せる時間の業務知識 状態不変条件1「別々の予約が押さえている範囲は、重ならない」
//   heldWhilePromised     時間を押さえて手放すまでの業務連携「許さない状態の組み合わせ」の一つめ。返事か代金を待つか、成立した申込みの時間は、空いていない
//   moneyHasPlace         申込みと成立の業務知識 状態不変条件3「成立しなかった申込みの代金は、受け取っていないか、返す義務がある」
//   neverRefusedForEnded  同じ業務連携の「許さない状態の組み合わせ」の三つめ。終わった申込みや、後から来た申込みを理由に断らない
// パターンの比較には使わず、カード会社に求める保証だけを見る性質：chargedOnce。一つの申込みの代金を、二度受け取らない
//
// 場面：base は成立している予約（時間1）。change は同じ人が求めた変更（時間2）。other は別の人の申込みで、時間1か2を求める。
// 失敗：処理が途中で止まる、カード会社の答えが届かないか遅れる、同じ頼みと知らせがもう一度届く、知らせの順が入れ替わる、期限が来る。
// 期限は申込みごとに進む。0 返事の期限の前、1 返事の期限の後、2 代金を待つ期限の後。
// 条件、状態、失敗、操作はこのファイルで一度だけ書き、パターンは Pattern の値だけで区別する。
// 捨てたもの：値段、清掃の時間、外の予定、取り下げと断り（期限切れと同じ形）、枠を取る段階、取り消し。
//
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepOne --invariants neverTwoPromised heldWhilePromised moneyHasPlace neverRefusedForEnded chargedOnce → 違反なし。パターン1
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepOneNoRecheck --invariants neverTwoPromised
//     → 違反。パターン1から REQ-1 と REQ-2 を外し、読んだ時の空きのまま確定すると、二人に約束する。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepOneCallFirst --invariants moneyHasPlace
//     → 違反。頼んだことを残す前にカード会社に頼むと、受け取った代金をだれも知らない。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepOneDropLate --invariants moneyHasPlace
//     → 違反。成立しなかったと決めた後に届いた答えを捨てると、受け取った代金の行き先が無い。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepOneNewNumber --invariants chargedOnce
//     → 違反。REQ-6 を外し、頼み直すたびに別の番号として扱われると、二度受け取る。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepLease --invariants neverTwoPromised
//     → 違反。パターン2は、承認を残した後、押さえの期限を延ばす前に止まると、別の人が同じ時間を押さえる。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepLease --invariants heldWhilePromised
//     → 違反。同じ順序で、代金を待つ申込みの時間が空く。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepLease --invariants moneyHasPlace → 違反なし。パターン2の代金の行き先
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepLease --invariants neverRefusedForEnded
//     → 違反。終わった申込みの押さえが、期限まで残る。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepLeaseLong --invariants neverTwoPromised
//     → 違反。初めから代金を待つ期限まで押さえても、成立した後、期限の無い押さえに替える前に止まると、成立した予約の時間が空く。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepLeaseFixed --invariants neverTwoPromised heldWhilePromised moneyHasPlace → 違反なし。成立の前に、押さえを期限の無いものに替える
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepLeaseFixed --invariants neverRefusedForEnded
//     → 違反。終わった申込みの押さえが残ることは、直らない。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepLeaseOrdered --invariants neverTwoPromised heldWhilePromised moneyHasPlace neverRefusedForEnded → 違反なし。手放す知らせを残し、番号の順に処理する
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepSaga --invariants neverTwoPromised → 違反なし。パターン3でも、二人には約束しない
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepSaga --invariants heldWhilePromised
//     → 違反。パターン3は、答えが来ないことを失敗とみなし、期限の前に承認された申込みの時間を空ける。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepSaga --invariants moneyHasPlace
//     → 違反。戻す処理が、遅れていた代金の頼みを追い越す。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepSaga --invariants neverRefusedForEnded
//     → 違反。押さえる求めと手放す知らせの順が入れ替わる。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepSagaAsk --invariants neverTwoPromised heldWhilePromised moneyHasPlace → 違反なし。答えを尋ね続け、終わった後に届いた代金も残す
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepSagaAsk --invariants neverRefusedForEnded
//     → 違反。順の入れ替わりは、直らない。
//   quint verify "時間の押さえと代金の受け取りの比較.qnt" --backend=tlc --step=stepSagaOrdered --invariants neverTwoPromised heldWhilePromised moneyHasPlace neverRefusedForEnded → 違反なし。番号の順に処理する
//   quint test "時間の押さえと代金の受け取りの比較.qnt" → 三つのパターンで、成立と失敗が最後まで終わる例
module hold_patterns {
  type Pattern = {
    together: bool,    // 時間を押さえることと手放すことを、申込みの状態と同じトランザクションで確定する
    rechecks: bool,    // 確定する時点の空きで、重なりを拒む（REQ-1、REQ-2）
    lease: int,        // 押さえが自然に終わる期限。1 返事の期限、2 代金を待つ期限、3 期限なし
    fixFirst: bool,    // 成立を確定する前に、押さえを期限の無いものに替える
    noted: bool,       // 手放す知らせを、申込みの終わりと同じトランザクションで残す
    numbered: bool,    // 求めと知らせに受け付けた順の番号を付け、番号の順に処理する
    recordFirst: bool, // カード会社に頼む前に、頼むことを残す
    sameNumber: bool,  // カード会社は、同じ番号の頼みを一度しか受け取らない（REQ-6）
    waits: bool,       // 代金の答えが来なければ、期限まで尋ね続ける。false なら、失敗とみなしてすぐ戻す
    lateKept: bool,    // 終わった後に受け取れたと分かった代金を、返す義務として残す
  }
  // パターン1：一つのデータベースで、時間と申込みを一緒に確定する。
  pure val ONE: Pattern = { together: true, rechecks: true, lease: 3, fixFirst: false, noted: true, numbered: false,
    recordFirst: true, sameNumber: true, waits: true, lateKept: true }
  // パターン2：別の置き場で、時間を期限付きで押さえ、後から申込みを確定する。
  pure val LEASE: Pattern = { ...ONE, together: false, lease: 1, noted: false }
  pure val LEASE_LONG: Pattern = { ...LEASE, lease: 2 }
  pure val LEASE_FIXED: Pattern = { ...LEASE_LONG, fixFirst: true }
  pure val LEASE_ORDERED: Pattern = { ...LEASE_FIXED, noted: true, numbered: true }
  // パターン3：時間、申込み、代金を別々に確定し、失敗したら前の手順を戻す。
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
  action stepLease = stepOf(LEASE)
  action stepLeaseLong = stepOf(LEASE_LONG)
  action stepLeaseFixed = stepOf(LEASE_FIXED)
  action stepLeaseOrdered = stepOf(LEASE_ORDERED)
  action stepSaga = stepOf(SAGA)
  action stepSagaAsk = stepOf(SAGA_ASK)
  action stepSagaOrdered = stepOf(SAGA_ORDERED)
  // パターン1から、頼った保証と決まりを外したもの
  action stepOneNoRecheck = stepOf({ ...ONE, rechecks: false })
  action stepOneCallFirst = stepOf({ ...ONE, recordFirst: false })
  action stepOneDropLate = stepOf({ ...ONE, lateKept: false })
  action stepOneNewNumber = stepOf({ ...ONE, sameNumber: false })
  action step = stepOne

  // どのパターンにも当てる条件
  def promised(a: str): bool = status.get(a) == "agreed" or (status.get(a) == "paying" and phase.get(a) < 2) or (status.get(a) == "waiting" and phase.get(a) < 1)
  val neverTwoPromised = APPS.forall(a => APPS.forall(b => not(rival(a, b) and promised(a) and promised(b) and cell.get(a) == cell.get(b))))
  val heldWhilePromised = not(early) and APPS.forall(a => promised(a) implies live(a))
  val moneyHasPlace = ASKS.forall(a => card.get(a) == "taken" implies
    (Set("agreed", "waiting").contains(status.get(a)) or duty.contains(a) or (ordered.contains(a) and not(heard.contains(a)))))
  val neverRefusedForEnded = not(unfair)
  val chargedOnce = ASKS.forall(a => times.get(a) <= 1)

  // 場面に届く例
  // パターン1：期限の前に承認し、期限の後に代金の答えが届いて、変更が成立する。待つ間に同じ時間を求めた人は断られる。
  run oneChangeAgreedTest =
    init.then(apply(ONE, "change", 2)).then(approve("change")).then(tick("change")).then(charge(ONE, "change", true)).then(apply(ONE, "other", 2))
      .expect(status.get("other") == "ended").then(hearMoney(ONE, "change"))
      .expect(status.get("change") == "agreed" and status.get("base") == "ended" and holds == Set("change"))
  // パターン1：変更の代金を受け取れず、元の予約が残る。空いた時間は、すぐに別の人が押さえられる。
  run oneChangeFailedTest =
    init.then(apply(ONE, "change", 2)).then(approve("change")).then(charge(ONE, "change", false)).then(hearMoney(ONE, "change"))
      .expect(status.get("base") == "agreed" and holds == Set("base")).then(apply(ONE, "other", 2)).expect(holds == Set("base", "other"))
  // パターン1：打ち切った後に代金が受け取られ、返す義務が残る。
  run oneLateMoneyTest =
    init.then(apply(ONE, "other", 2)).then(approve("other")).then(tick("other")).then(tick("other")).then(giveUpMoney(ONE, "other"))
      .then(charge(ONE, "other", true)).then(hearMoney(ONE, "other")).expect(duty == Set("other") and moneyHasPlace)
  // 二人が同じ時間を続けて求める。後の人は押さえられない。
  run oneSecondRefusedTest = init.then(apply(ONE, "other", 2)).then(apply(ONE, "change", 2)).expect(status.get("change") == "ended" and holds == Set("base", "other"))
  // パターン2：押さえ、延ばし、成立の後に期限の無いものに替える。
  run leaseAgreedTest =
    init.then(apply(LEASE, "other", 2)).then(handle(LEASE, { n: 0, hold: true, app: "other" })).then(hearHold("other")).then(approve("other")).then(extend("other"))
      .then(tick("other")).then(charge(LEASE, "other", true)).then(hearMoney(LEASE, "other")).then(fix(LEASE, "other")).expect(until.get("other") == 3 and heldWhilePromised)
  // パターン2：延ばす前に期限が来て、別の人が同じ時間を押さえる。
  run leaseLostTest =
    init.then(apply(LEASE, "other", 2)).then(handle(LEASE, { n: 0, hold: true, app: "other" })).then(hearHold("other")).then(approve("other")).then(tick("other"))
      .expect(not(heldWhilePromised)).then(apply(LEASE, "change", 2)).then(handle(LEASE, { n: 0, hold: true, app: "change" })).expect(answer.get("change") == "yes")
  // パターン3：押さえ、代金、成立が別々に確定し、元の時間を手放す知らせが届く。
  run sagaAgreedTest =
    init.then(apply(SAGA, "change", 2)).then(handle(SAGA, { n: 0, hold: true, app: "change" })).then(hearHold("change")).then(approve("change"))
      .then(charge(SAGA, "change", true)).then(hearMoney(SAGA, "change")).then(handle(SAGA, { n: 0, hold: false, app: "base" })).expect(holds == Set("change"))
  // パターン3：手放す知らせが先に届き、押さえる求めが後から届く。番号があれば、順に処理する。
  run sagaReorderTest =
    init.then(apply(SAGA_ORDERED, "other", 2)).then(giveUpHold(SAGA_ORDERED, "other")).then(handle(SAGA_ORDERED, { n: 2, hold: false, app: "other" })).fail()
}
