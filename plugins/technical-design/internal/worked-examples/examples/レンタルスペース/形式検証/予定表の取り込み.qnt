// 貸す人の予定表から、前に取り込んだ所からの差分を取り込む。途中で止まる、二つの取り込みが重なる、カーソルが無効になって全件を取り直す、のどれが起きても、予定を取りこぼさないか。
// 性質と、もとになる業務の決まり：
//   caughtUp   貸し出せる時間の業務知識「外の予定」。カーソルの時点の予定表と、運営が持つ予定が同じである。予定があるのに無いと記録すると、その時間で新しい約束を成立させる
//
// 場面：一人の貸す人の予定表に、予定が一つある。貸す人は、書く、直す、消す、もう一度書く、を合わせて四回まで行う。
// 予定表は、書き換えるたびに番号を一つ進める。カーソルは、その番号までを取り込んだことを表す。
// 失敗：取り込みの答えが遅れて届く、二つの取り込みが重なる、保存の途中で止まる、カーソルが無効になる。
// 全件の取り直しで返るのは、いまある予定だけである。消えた予定は、答えに無いことでしか分からない。
// 捨てたもの：変わったという知らせ（届かないことがあるので、取り込みを始めるきっかけにしか使わない）、複数の予定、予定の時間。
//
//   quint verify "予定表の取り込み.qnt" --backend=tlc --step=step --invariants caughtUp → 違反なし。選んだ手順
//   quint verify "予定表の取り込み.qnt" --backend=tlc --step=stepMarkFirst --invariants caughtUp
//     → 違反。カーソルを先に残し、予定を残す前に止まると、その予定は二度と届かない。
//   quint verify "予定表の取り込み.qnt" --backend=tlc --step=stepAnyOrder --invariants caughtUp
//     → 違反。先に始めた取り込みの答えが後から届くと、カーソルが古い所へ戻る。全件の答えなら、新しい予定を消えたとみなす（olderAnswerLosesTest）。
//   quint verify "予定表の取り込み.qnt" --backend=tlc --step=stepAddOnly --invariants caughtUp
//     → 違反。全件の取り直しで、答えに無い予定を終わらせないと、消えた予定が時間を塞ぎ続ける。
//   quint verify "予定表の取り込み.qnt" --backend=tlc --step=stepLargeNumber --invariants caughtUp
//     → 違反。消えたとみなした予定に大きな番号を付けると、もう一度書かれた予定を古いとみなして捨てる。
//   quint test "予定表の取り込み.qnt" → 差分と全件の取り直しで追いつく例
module calendar_import {
  type Plan = { together: bool, checksMark: bool, removes: bool, next: bool }
  type Answer = { from: int, upTo: int, full: bool }
  pure val CHOSEN: Plan = { together: true, checksMark: true, removes: true, next: true }
  pure val WRITES = 4

  var there: int -> bool       // 書き換えの番号ごとに、その時点で予定があるか
  var last: int                // 予定表の、いちばん後の番号
  var stale: bool              // カーソルが無効になった
  var answers: Set[Answer]     // 予定表が返し、まだ保存していない答え
  var mark: int                // どこまで取り込んだか
  var kept: { no: int, on: bool } // 運営が持つ、いちばん新しい書き換え
  var half: Set[{ no: int, on: bool }] // カーソルだけを残し、これから残す書き換え。止まると忘れる

  action init = all { there' = 0.to(WRITES).mapBy(_ => false), last' = 0, stale' = false, answers' = Set(), mark' = 0, kept' = { no: 0, on: false }, half' = Set() }
  action hostWrites(on: bool): bool = all {
    last < WRITES, on or there.get(last), there' = there.set(last + 1, on), last' = last + 1,
    stale' = stale, answers' = answers, mark' = mark, kept' = kept, half' = half,
  }
  action markExpires = all { not(stale), stale' = true, there' = there, last' = last, answers' = answers, mark' = mark, kept' = kept, half' = half }
  // 取り込みを頼む。同時に二つまで重なる。
  action ask = all {
    answers.size() < 2, answers' = answers.union(Set({ from: mark, upTo: last, full: stale })),
    there' = there, last' = last, stale' = stale, mark' = mark, kept' = kept, half' = half,
  }
  pure def result(p: Plan, k: { no: int, on: bool }, a: Answer, on: bool): { no: int, on: bool } =
    if (a.full and not(on)) (if (p.removes and k.on) { no: if (p.next) k.no + 1 else 99, on: false } else k)
    else if (a.upTo > k.no and a.upTo > a.from or (a.full and a.upTo > k.no)) { no: a.upTo, on: on } else k
  // 答えを保存する。頼んだ時のカーソルが、いまのカーソルと違えば捨てる。
  action save(p: Plan, a: Answer): bool = {
    val r = result(p, kept, a, there.get(a.upTo))
    val ok = not(p.checksMark) or a.from == mark
    all {
      answers.contains(a), half == Set(), answers' = answers.exclude(Set(a)),
      mark' = if (ok) a.upTo else mark, stale' = if (ok and a.full) false else stale,
      kept' = if (ok and p.together) r else kept, half' = if (ok and not(p.together)) Set(r) else half,
      there' = there, last' = last,
    }
  }
  action saveRest = all { half != Set(), nondet r = half.oneOf() kept' = r, half' = Set(), there' = there, last' = last, stale' = stale, answers' = answers, mark' = mark }
  action crash = all { half' = Set(), answers' = Set(), there' = there, last' = last, stale' = stale, mark' = mark, kept' = kept }
  action stepOf(p: Plan): bool = any {
    { nondet on = Set(true, false).oneOf() hostWrites(on) }, markExpires, ask,
    all { answers != Set(), nondet a = answers.oneOf() save(p, a) }, saveRest, crash,
  }
  action step = stepOf(CHOSEN)
  action stepMarkFirst = stepOf({ ...CHOSEN, together: false })
  action stepAnyOrder = stepOf(ANY_ORDER)
  action stepAddOnly = stepOf({ ...CHOSEN, removes: false })
  action stepLargeNumber = stepOf({ ...CHOSEN, next: false })

  val caughtUp = half != Set() or kept.on == there.get(mark)

  run deltaTest = init.then(hostWrites(true)).then(ask).then(save(CHOSEN, { from: 0, upTo: 1, full: false })).expect(kept == { no: 1, on: true } and mark == 1)
  // 消した後にカーソルが無効になり、全件の取り直しで消えたと分かる。もう一度書いた予定も届く。
  run removedThenBackTest =
    init.then(hostWrites(true)).then(ask).then(save(CHOSEN, { from: 0, upTo: 1, full: false })).then(hostWrites(false)).then(markExpires).then(ask)
      .then(save(CHOSEN, { from: 1, upTo: 2, full: true })).expect(not(kept.on)).then(hostWrites(true)).then(ask)
      .then(save(CHOSEN, { from: 2, upTo: 3, full: false })).expect(kept == { no: 3, on: true })
  // 重なった二つのうち、後に届いた古い答えは捨てる。
  run olderAnswerDroppedTest =
    init.then(markExpires).then(ask).then(hostWrites(true)).then(ask).then(save(CHOSEN, { from: 0, upTo: 1, full: true }))
      .then(save(CHOSEN, { from: 0, upTo: 0, full: true })).expect(kept.on and mark == 1)
  // カーソルを比べないと、古い全件の答えが新しい予定を消したとみなし、取り直しても、その予定は戻らない。
  pure val ANY_ORDER: Plan = { ...CHOSEN, checksMark: false }
  run olderAnswerLosesTest =
    init.then(markExpires).then(ask).then(hostWrites(true)).then(ask).then(save(ANY_ORDER, { from: 0, upTo: 1, full: true }))
      .then(save(ANY_ORDER, { from: 0, upTo: 0, full: true })).then(ask).then(save(ANY_ORDER, { from: 0, upTo: 1, full: false }))
      .expect(there.get(mark) and not(kept.on))
}
