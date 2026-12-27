// 同じ日に始まる使い方を、二つの画面で記録し、直しても、使い方は一日に一つで、先の内容が黙って消えないか。
// 確かめる決まりと、性質の名前：
//   業務知識 状態不変条件1「一つの対象で、同じ日に始まる使い方は、一つだけである」   onePerDay
//   業務知識「使い方が変わったことを記録する」、「使い方の誤りを直す」の拒否条件       nothingLost
//   業務知識「使い方が変わったことを記録する」 同じ内容なら増やさない                  sameIsAccepted
//
// どちらの操作も、読む一歩と確定する一歩に分けた。応答が届かずに、同じ操作がもう一度届くこともある。
// 日は三つ、仕事に使う広さは1か2。広さが正しいかは「使い方の変化と訂正の順序.qnt」で調べる。直した回数は三回まで。
//
//   quint verify "同じ日に始まる使い方の重なり.qnt" --backend=tlc --invariants onePerDay nothingLost sameIsAccepted → 違反なし
//   quint test "同じ日に始まる使い方の重なり.qnt" → 重なりが起きる例
module same_day_usage {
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

  action step = stepBy(ALL)
  val onePerDay = DAYS.forall(d => at(usages, d).size() <= 1)
  val nothingLost = not(lost)
  val sameIsAccepted = not(refusedSame)

  // 二つの画面が、同じ日の違う広さを記録する。先の一つが残る。
  run bothTest = init.then(lookToAdd(1, 2, 1)).then(lookToAdd(2, 2, 2)).then(finish(ALL, 1)).then(finish(ALL, 2)).expect(at(usages, 2).map(u => u.area) == Set(1))
  // 始まりの日を直す間に、その日の使い方が記録される。直さない。
  run movedOntoTest = init.then(lookToFix(1, { no: 1, day: 1, area: 2 }, 2, 2)).then(lookToAdd(2, 2, 1)).then(finish(ALL, 2)).then(finish(ALL, 1)).expect(at(usages, 1).size() == 1)
  // 同じ操作が二度届く。
  run sentTwiceTest = init.then(lookToAdd(1, 2, 1)).then(sendAgain(1, 2)).then(finish(ALL, 1)).then(finish(ALL, 2)).expect(usages.size() == 2)
}
