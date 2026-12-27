// 「直さない」と決めた後に、支払いが分かれるかまとまっても、決定が外れたり、見ていない違いに効いたりしないか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「決定の後に組み替わる支払い.qnt」にある。
//
//   quint verify "決定の後に組み替わる支払い_直す前.qnt" --backend=tlc --step=stepUnlinked --invariants regroupKeepsUnlinked
//     → 違反。金額は同じなのに、支払いが分かれただけで「直さない」が効かなくなり、また尋ねた。
//   quint verify "決定の後に組み替わる支払い_直す前.qnt" --backend=tlc --step=stepOldUnits --invariants regroupKeepsOldUnits
//     → 違反。違いのあった二件がまとまっただけで、「直さない」が効かなくなった。
//   quint verify "決定の後に組み替わる支払い_直す前.qnt" --backend=tlc --step=stepTotalOnly --invariants neverForUnseenTotal
//     → 違反。Aの違いを見て決めた後に、Aが元に戻り、Bに同じ額の違いが生まれた。見ていないBの違いに「直さない」が効いた。
module decided_then_regrouped_before {
  // どの決まりを当てるか。
  //   linksNow       分かれた支払いを、元の支払いと同じ単位で比べる
  //   linksDecision  決めた時の違いにも、いまのつながりを当てる
  //   perUnit        単位ごとに比べる。偽なら、合計の増減だけを比べる
  type Rule = { linksNow: bool, linksDecision: bool, perUnit: bool }
  pure val ALL: Rule = { linksNow: true, linksDecision: true, perUnit: true }
  pure val UNITS: Set[int] = Set(1, 2)
  pure val SLOTS: Set[int] = 1.to(4)
  // unit  つながりでたどった単位。own は、つながりをたどらない時の、支払いごとの単位
  type Pay = { on: bool, unit: int, own: int, yen: int }
  type Diff = { filed: int, now: int }
  type Decision = { made: bool, seen: int -> Diff }     // 決めた時の、単位ごとの金額
  var pays: int -> Pay
  var root: int -> int          // 申告した時の単位が、いまどの単位か
  var decision: Decision
  var regroups: int
  var changes: int
  var onlyRegrouped: bool       // 決めた後に、金額を変えない組み替えしか起きていない（検査のためだけに持つ）

  pure def filed(u: int): int = if (u == 1) 3 else if (u == 2) 2 else 0
  pure def filedOf(rt: int -> int, u: int): int = UNITS.filter(x => rt.get(x) == u).fold(0, (a, x) => a + filed(x))
  pure def nowOf(ps: int -> Pay, u: int): int = SLOTS.filter(i => ps.get(i).on and ps.get(i).unit == u).fold(0, (a, i) => a + ps.get(i).yen)
  // 決めた時の違いを、いまの単位にまとめ直す。決めた時に違いの無かった単位は、決定に残っていない。
  pure def differs(d: Diff): bool = d.filed != d.now
  pure def seenAs(d: Decision, rt: int -> int, u: int, links: bool): Diff = {
    val us = UNITS.filter(x => differs(d.seen.get(x)) and (if (links) rt.get(x) else x) == u)
    { filed: us.fold(0, (a, x) => a + d.seen.get(x).filed), now: us.fold(0, (a, x) => a + d.seen.get(x).now) }
  }
  // いまの違い。つながりをたどらないなら、分かれた後の支払いは、申告した金額が0円の、別の単位になる。
  pure def current(ps: int -> Pay, rt: int -> int, u: int): Diff = { filed: filedOf(rt, u), now: nowOf(ps, u) }
  val linked = UNITS.map(u => root.get(u))
  val strays = SLOTS.filter(i => pays.get(i).on and pays.get(i).own > 2)
  def effective(r: Rule): bool = and {
    decision.made,
    r.linksNow or strays == Set(),
    if (r.perUnit) UNITS.forall(u => {
      val c = current(pays, root, u)
      val s = seenAs(decision, root, u, r.linksDecision)
      if (differs(c)) c == s else not(differs(s))
    }) else UNITS.fold(0, (a, u) => a + nowOf(pays, u) - filedOf(root, u)) == UNITS.fold(0, (a, u) => a + decision.seen.get(u).now - decision.seen.get(u).filed),
  }

  action init = all {
    pays' = SLOTS.mapBy(i => { on: i <= 2, unit: if (i <= 2) i else 0, own: i, yen: if (i == 1) 3 else if (i == 2) 2 else 0 }),
    root' = UNITS.mapBy(u => u), decision' = { made: false, seen: UNITS.mapBy(_ => { filed: 0, now: 0 }) }, regroups' = 0, changes' = 0, onlyRegrouped' = false,
  }
  action change(i: int, n: int): bool = all {
    pays.get(i).on, pays.get(i).yen != n, changes < 3, pays' = pays.set(i, { ...pays.get(i), yen: n }), changes' = changes + 1, onlyRegrouped' = false,
    root' = root, decision' = decision, regroups' = regroups,
  }
  // 一件が、二件に分かれる。金額の合計は変わらない。
  action split(i: int, n: int): bool = all {
    regroups < 2, pays.get(i).on, n > 0, n < pays.get(i).yen, SLOTS.exists(j => not(pays.get(j).on)),
    nondet j = SLOTS.filter(k => not(pays.get(k).on)).oneOf()
    pays' = pays.set(i, { ...pays.get(i), yen: n, own: 3 }).set(j, { on: true, unit: pays.get(i).unit, own: 4, yen: pays.get(i).yen - n }),
    regroups' = regroups + 1, root' = root, decision' = decision, changes' = changes, onlyRegrouped' = onlyRegrouped,
  }
  // 二件が一件にまとまる。二件とも、決めた時に違いがあったなら、金額の変わらない組み替えと数える。
  // 違いのあった単位と無かった単位がまとまれば、比べる金額が変わるので、あらためて決める。
  action join(i: int, j: int): bool = {
    val u = pays.get(i).unit
    val v = pays.get(j).unit
    val low = if (u < v) u else v
    val both = u == v or UNITS.filter(x => Set(u, v).contains(root.get(x))).forall(x => differs(decision.seen.get(x)))
    all {
      regroups < 2, i < j, pays.get(i).on, pays.get(j).on, regroups' = regroups + 1,
      pays' = SLOTS.mapBy(k =>
        if (k == i) { ...pays.get(i), unit: low, yen: pays.get(i).yen + pays.get(j).yen }
        else if (k == j) { on: false, unit: 0, own: k, yen: 0 }
        else if (pays.get(k).on and pays.get(k).unit == v) { ...pays.get(k), unit: low } else if (pays.get(k).on and pays.get(k).unit == u) { ...pays.get(k), unit: low } else pays.get(k)),
      root' = UNITS.mapBy(x => if (Set(u, v).contains(root.get(x))) low else root.get(x)),
      decision' = decision, changes' = changes, onlyRegrouped' = (onlyRegrouped and both),
    }
  }
  // 違いを見て「直さない」と決める。まとまった後の単位は、小さい番号に残す。
  action decide = all {
    UNITS.exists(u => differs(current(pays, root, u))),
    decision' = { made: true, seen: UNITS.mapBy(u => current(pays, root, u)) }, onlyRegrouped' = true,
    pays' = pays, root' = root, regroups' = regroups, changes' = changes,
  }
  action stutter = all { pays' = pays, root' = root, decision' = decision, regroups' = regroups, changes' = changes, onlyRegrouped' = onlyRegrouped }
  action stepBy(r: Rule): bool = {
    nondet i = SLOTS.oneOf()
    any {
      { nondet n = 0.to(3).oneOf() change(i, n) }, { nondet n = 1.to(3).oneOf() split(i, n) }, { nondet j = SLOTS.oneOf() join(i, j) },
      decide, stutter,
    }
  }

  // 分かれた支払いを、元の支払いとつなげずに比べる。
  action stepUnlinked = stepBy({ ...ALL, linksNow: false })
  // 決めた時の違いは、決めた時の単位のまま比べる。
  action stepOldUnits = stepBy({ ...ALL, linksDecision: false })
  // 合計の増減だけを比べる。
  action stepTotalOnly = stepBy({ ...ALL, perUnit: false })
  action step = stepUnlinked
  // 決定が効いているなら、いまの違いは、決めた時に見た金額をまとめ直したものと同じである。
  def unseen(r: Rule): bool = effective(r) and UNITS.exists(u => {
    val all2 = UNITS.filter(x => root.get(x) == u)
    differs(current(pays, root, u)) and current(pays, root, u) != { filed: all2.fold(0, (a, x) => a + decision.seen.get(x).filed), now: all2.fold(0, (a, x) => a + decision.seen.get(x).now) }
  })
  val neverForUnseen = not(unseen(ALL))
  val regroupKeeps = onlyRegrouped implies effective(ALL)
  val regroupKeepsUnlinked = onlyRegrouped implies effective({ ...ALL, linksNow: false })
  val regroupKeepsOldUnits = onlyRegrouped implies effective({ ...ALL, linksDecision: false })
  val neverForUnseenTotal = not(unseen({ ...ALL, perUnit: false }))
}
