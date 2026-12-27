// 予定表の取り込みの手順から、条件を一つずつ外すと何が起きるか。
// 設計の参照先 [途中で止まっても予定とカーソルをそろえる](../機能/外の予定の取り込み.md#途中で止まっても予定とカーソルをそろえる)
// 性質、前提、捨てたものは「予定表の取り込み.qnt」と同じである。stepAsAgreed は今の手順のままで、ほかは条件を一つずつ外した形である。
module calendar_import_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = stepOf(CHOSEN)

  val caughtUp = half != Set() or kept.on == there.get(mark)

  // カーソルを先に残し、予定を後から残す。
  action stepMarkFirst = stepOf({ ...CHOSEN, together: false })
  // 頼んだ時のカーソルと、いまのカーソルを比べない。
  action stepAnyOrder = stepOf({ ...CHOSEN, checksMark: false })
  // 全件の答えに無い予定を、終わらせない。
  action stepAddOnly = stepOf({ ...CHOSEN, removes: false })
  // 消えたとみなした予定に、最後の番号の次ではなく、大きな番号を付ける。
  action stepLargeNumber = stepOf({ ...CHOSEN, next: false })
}
