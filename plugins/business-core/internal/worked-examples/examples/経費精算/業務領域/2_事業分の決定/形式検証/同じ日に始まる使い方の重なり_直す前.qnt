// 同じ日に始まる使い方を、二つの画面で記録し、直しても、使い方は一日に一つで、先の内容が黙って消えないか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「同じ日に始まる使い方の重なり.qnt」にある。
//
//   quint verify "同じ日に始まる使い方の重なり_直す前.qnt" --backend=tlc --step=stepDayStale --invariants nothingLost
//     → 違反。別の画面で先に記録した内容が、知らないうちに置き換わった。
//   quint verify "同じ日に始まる使い方の重なり_直す前.qnt" --backend=tlc --step=stepMoveUnchecked --invariants onePerDay
//     → 違反。始まりの日を直す間に、その日に始まる使い方が記録され、同じ日に二つになった。
//   quint verify "同じ日に始まる使い方の重なり_直す前.qnt" --backend=tlc --step=stepFixStale --invariants nothingLost
//     → 違反。直している間に足された使い方を見ないまま、直した。
//   quint verify "同じ日に始まる使い方の重なり_直す前.qnt" --backend=tlc --step=stepSameRefused --invariants sameIsAccepted
//     → 違反。応答が届かずに送り直した記録が、拒まれた。
module same_day_usage_before {
  // どの決まりを当てるか。
  //   dayFresh    記録を確定する時点で、同じ日に始まる使い方が無いことを確かめる
  //   moveChecks  始まりの日を直す時、直した後の日に、ほかの使い方が無いことを確かめる
  //   fixFresh    誤りを直す時、使い方が見た後に変わっていないことを確かめる
  //   sameIsOk    同じ日に同じ内容があれば、拒まずに、すでにあると返す
  type Rule = { dayFresh: bool, moveChecks: bool, fixFresh: bool, sameIsOk: bool }
  pure val ALL: Rule = { dayFresh: true, moveChecks: true, fixFresh: true, sameIsOk: true }
  type Usage = { no: int, day: int, area: int }
  type Work = { what: str, day: int, area: int, target: int, seen: Set[Usage] }
  pure val HANDS: Set[int] = Set(1, 2)
  pure val DAYS: Set[int] = Set(1, 2, 3)
  pure val IDLE: Work = { what: "", day: 0, area: 0, target: 0, seen: Set() }
  var usages: Set[Usage]
  var works: int -> Work
  var count: int               // 足すか直した回数（番号を兼ねる）
  var lost: bool               // 見ていない内容を、置き換えたか消した（検査のためだけに持つ）
  var refusedSame: bool        // 同じ内容なのに、違うと答えた（検査のためだけに持つ）

  action init = all { usages' = Set({ no: 1, day: 1, area: 2 }), works' = HANDS.mapBy(_ => IDLE), count' = 1, lost' = false, refusedSame' = false }
  action hold = all { usages' = usages, count' = count, lost' = lost, refusedSame' = refusedSame }
  pure def at(s: Set[Usage], d: int): Set[Usage] = s.filter(u => u.day == d)
  action lookToAdd(h: int, d: int, a: int): bool = all {
    works.get(h).what == "", at(usages, d) == Set(), works' = works.set(h, { what: "記録", day: d, area: a, target: 0, seen: usages }), hold,
  }
  // 広さか、始まりの日を直す。
  action lookToFix(h: int, u: Usage, d: int, a: int): bool = all {
    works.get(h).what == "", usages.contains(u), u.day != d or u.area != a, at(usages.exclude(Set(u)), d) == Set(),
    works' = works.set(h, { what: "直す", day: d, area: a, target: u.no, seen: usages }), hold,
  }
  action finish(r: Rule, h: int): bool = {
    val w = works.get(h)
    val there = at(usages, w.day)
    val same = there.exists(u => u.area == w.area)
    val old = usages.filter(u => u.no == w.target)
    val adds = if (r.dayFresh) there == Set() else at(w.seen, w.day) == Set()
    // 日を確かめないなら、同じ日の使い方を置き換える。
    val fixes = and { old != Set(), r.fixFresh implies usages == w.seen, r.moveChecks implies there.exclude(old) == Set() }
    val base = if (w.what == "記録") usages.exclude(there) else usages.exclude(old)
    val ok = if (w.what == "記録") adds else fixes
    all {
      w.what != "", count < 5, works' = works.set(h, IDLE),
      usages' = if (ok) base.union(Set({ no: count + 1, day: w.day, area: w.area })) else usages,
      count' = if (ok) count + 1 else count,
      lost' = (lost or (ok and (if (w.what == "記録") there != Set() else old.exists(u => not(w.seen.contains(u))) or usages != w.seen))),
      refusedSame' = (refusedSame or (w.what == "記録" and not(ok) and same and not(r.sameIsOk))),
    }
  }
  // 応答が届かず、同じ操作がもう一度届く。
  action sendAgain(h: int, k: int): bool = all { h != k, works.get(h).what != "", works.get(k).what == "", works' = works.set(k, works.get(h)), hold }
  action stutter = all { works' = works, hold }
  action stepBy(r: Rule): bool = {
    nondet h = HANDS.oneOf()
    nondet d = DAYS.oneOf()
    nondet a = Set(1, 2).oneOf()
    any {
      lookToAdd(h, d, a), { nondet u = usages.oneOf() lookToFix(h, u, d, a) }, finish(r, h), { nondet k = HANDS.oneOf() sendAgain(h, k) }, stutter,
    }
  }

  // 読んだ時に無かったので、同じ日の使い方を置き換える。
  action stepDayStale = stepBy({ ...ALL, dayFresh: false })
  // 始まりの日を直す時、移った先の日を確かめない。使い方が変わったかも確かめない。
  action stepMoveUnchecked = stepBy({ ...ALL, moveChecks: false, fixFresh: false })
  // 見た後に使い方が変わっていても、直す。
  action stepFixStale = stepBy({ ...ALL, fixFresh: false })
  // 同じ内容でも、違う内容と同じに拒む。
  action stepSameRefused = stepBy({ ...ALL, sameIsOk: false })
  action step = stepDayStale
  val onePerDay = DAYS.forall(d => at(usages, d).size() <= 1)
  val nothingLost = not(lost)
  val sameIsAccepted = not(refusedSame)
}
