// 申告の記録、取り消し、税務署の答えの記録が重なっても、残る記録の種類が、決まりに合うか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「申告の記録と取り消しの重なり.qnt」にある。
//
//   quint verify "申告の記録と取り消しの重なり_直す前.qnt" --backend=tlc --step=stepAddStale --invariants kindsFit
//     → 違反。修正申告を記録する間に、前の確定申告が取り消され、修正申告だけが残った。
//   quint verify "申告の記録と取り消しの重なり_直す前.qnt" --backend=tlc --step=stepAddOnlyNew --invariants kindsFit
//     → 違反。期限の後の確定申告を記録した後に、期限の前に出していた申告を思い出して足した。後の申告は、修正申告か更正の請求のはずだったのに、確定申告のまま残った。
//   quint verify "申告の記録と取り消しの重なり_直す前.qnt" --backend=tlc --step=stepCancelStale --invariants kindsFit
//     → 違反。確定申告を取り消す間に修正申告が記録され、修正申告だけが残った。
//   quint verify "申告の記録と取り消しの重なり_直す前.qnt" --backend=tlc --step=stepTwice --invariants noTwins
//     → 違反。同じ申告を二つの画面から記録し、二件になった。
//   quint verify "申告の記録と取り消しの重なり_直す前.qnt" --backend=tlc --step=stepAnswerStale --invariants answersFit
//     → 違反。答えを記録する間に、同じ請求に先に答えが付いた。
module filings_overlap_before {
  // どの決まりを当てるか。
  //   addFresh     記録を確定する時点の記録で、種類を確かめる
  //   addChecksAll 足した後に残る、すべての記録の種類を確かめる
  //   cancelFresh  取り消しを確定する時点の記録で、残る記録の種類を確かめる
  //   onceEach     同じ申告がもうあれば、足さない
  //   answerFresh  答えを確定する時点で、請求が答えを待っていることを確かめる
  type Rule = { addFresh: bool, addChecksAll: bool, cancelFresh: bool, onceEach: bool, answerFresh: bool }
  pure val ALL: Rule = { addFresh: true, addChecksAll: true, cancelFresh: true, onceEach: true, answerFresh: true }
  pure val DEADLINE = 2
  // kind   確定申告 | 修正申告 | 更正の請求。answer は、請求に付いた答えの数
  type Entry = { kind: str, day: int, answer: int, dropped: bool }
  // 操作。what は add | cancel | answer
  type Work = { what: str, kind: str, day: int, target: int, seen: List[Entry] }
  var entries: List[Entry]
  var works: int -> Work
  var late: bool              // 答えの付いた請求か、取り消した請求に、答えが付いた（検査のためだけに持つ）
  pure val HANDS: Set[int] = Set(1, 2)
  pure val IDLE: Work = { what: "", kind: "", day: 0, target: -1, seen: [] }

  pure def live(es: List[Entry]): Set[int] = es.indices().filter(i => not(es[i].dropped))
  // その日より前に出した申告があるか。同じ日の中では、記録した順を出した順とする。
  pure def before(es: List[Entry], i: int): Set[int] =
    live(es).filter(j => j != i and (es[j].day < es[i].day or (es[j].day == es[i].day and j < i)))
  pure def fits(es: List[Entry], i: int): bool = {
    val first = before(es, i) == Set()
    if (first or es[i].day <= DEADLINE) es[i].kind == "確定申告" else es[i].kind != "確定申告"
  }
  pure def allFit(es: List[Entry]): bool = live(es).forall(i => fits(es, i))
  pure def waitingRequest(es: List[Entry]): bool = live(es).exists(i => es[i].kind == "更正の請求" and es[i].answer == 0)

  action init = all { entries' = [], works' = HANDS.mapBy(_ => IDLE), late' = false }
  pure def canAdd(r: Rule, es: List[Entry], e: Entry): bool = {
    val more = es.append(e)
    and {
      if (r.addChecksAll) allFit(more) else fits(more, more.length() - 1),
      not(e.kind == "更正の請求" and waitingRequest(es)),
    }
  }
  pure def canCancel(es: List[Entry], i: int): bool = not(es[i].dropped) and allFit(es.replaceAt(i, { ...es[i], dropped: true }))
  action start(h: int, w: Work): bool = all { works.get(h).what == "", works' = works.set(h, w), entries' = entries, late' = late }
  action startAdd(r: Rule, h: int, k: str, d: int): bool = all {
    entries.length() < 3, canAdd(r, entries, { kind: k, day: d, answer: 0, dropped: false }),
    start(h, { what: "add", kind: k, day: d, target: -1, seen: entries }),
  }
  action startCancel(h: int, i: int): bool = all { entries.indices().contains(i), canCancel(entries, i), start(h, { what: "cancel", kind: "", day: 0, target: i, seen: entries }) }
  action startAnswer(h: int, i: int): bool = all {
    entries.indices().contains(i), entries[i].kind == "更正の請求", entries[i].answer == 0, not(entries[i].dropped),
    start(h, { what: "answer", kind: "", day: 0, target: i, seen: entries }),
  }
  action finish(r: Rule, h: int): bool = {
    val w = works.get(h)
    val e = { kind: w.kind, day: w.day, answer: 0, dropped: false }
    val twin = live(entries).exists(i => entries[i].kind == w.kind and entries[i].day == w.day)
    val addOk = and { entries.length() < 3, r.onceEach implies not(twin), canAdd(r, if (r.addFresh) entries else w.seen, e) }
    all {
      w.what != "", works' = works.set(h, IDLE),
      if (w.what == "add") all { entries' = if (addOk) entries.append(e) else entries, late' = late }
      else if (w.what == "cancel") all {
        entries' = if (not(entries[w.target].dropped) and canCancel(if (r.cancelFresh) entries else w.seen, w.target))
          entries.replaceAt(w.target, { ...entries[w.target], dropped: true }) else entries,
        late' = late,
      } else {
        val t = entries[w.target]
        val ok = not(r.answerFresh) or (t.answer == 0 and not(t.dropped))
        all { entries' = if (ok) entries.replaceAt(w.target, { ...t, answer: t.answer + 1 }) else entries, late' = (late or (ok and (t.answer > 0 or t.dropped))) }
      },
    }
  }
  action stutter = all { entries' = entries, works' = works, late' = late }
  action stepBy(r: Rule): bool = {
    nondet h = HANDS.oneOf()
    any {
      { nondet k = Set("確定申告", "修正申告", "更正の請求").oneOf() nondet d = 1.to(4).oneOf() startAdd(r, h, k, d) },
      { nondet i = 0.to(2).oneOf() startCancel(h, i) }, { nondet i = 0.to(2).oneOf() startAnswer(h, i) }, finish(r, h), stutter,
    }
  }

  // 読んだ時の記録で種類を確かめる。
  action stepAddStale = stepBy({ ...ALL, addFresh: false })
  // 足す記録の種類だけを確かめる。
  action stepAddOnlyNew = stepBy({ ...ALL, addChecksAll: false })
  // 読んだ時の記録で、取り消せるかを確かめる。
  action stepCancelStale = stepBy({ ...ALL, cancelFresh: false })
  // 同じ申告がもうあっても足す。
  action stepTwice = stepBy({ ...ALL, onceEach: false })
  // 読んだ時のまま、請求への答えを付ける。
  action stepAnswerStale = stepBy({ ...ALL, answerFresh: false })
  action step = stepAddStale
  val kindsFit = allFit(entries)
  val noTwins = live(entries).forall(i => live(entries).forall(j => i == j or entries[i].kind != entries[j].kind or entries[i].day != entries[j].day))
  val oneWaitingRequest = live(entries).filter(i => entries[i].kind == "更正の請求" and entries[i].answer == 0).size() <= 1
  val answersFit = not(late)
}
