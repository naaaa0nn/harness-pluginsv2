// 使い方の変化と、測り間違いの訂正を、どの順で記録しても、どの日にも正しい割合が当たるか（条件を外したもの）。
// 確かめる決まり、性質、捨てたものは「使い方の変化と訂正の順序.qnt」と同じである。そこから、条件を一つずつ外した形を並べる。
//
//   quint verify "使い方の変化と訂正の順序_直す前.qnt" --backend=tlc --step=stepOneRate --invariants earlierDaysKept
//     → 違反。変わった日より前の割合まで変わる。
//   同じく --step=stepOnward --invariants rightOnceTold
//     → 違反。遅い日の変化を先に記録してあると、早い日の変化を記録した時に消える。
//   同じく --step=stepFixFirstOnly --invariants rightOnceTold
//     → 違反。前の広さから引いて求めた後の使い方に、同じ誤りが残る。
//   同じく --step=stepStaleChange --invariants rightOnceTold
//     → 違反。訂正の前の広さから引いた値が、訂正の後に確定する。
//   同じく --step=stepStaleFix --invariants rightOnceTold
//     → 違反。訂正が読んだ後に足された使い方に、同じ誤りが残る。
module usage_order_before {
  pure val DAYS: Set[int] = Set(1, 2, 3)
  pure def right(d: int): int = 4 - d

  // size は記録した広さ。-1 は、その日に始まる使い方が無いことを表す。wrong は、押し入れを含む誤りが入っているか。
  type Usage = { size: int, wrong: bool }
  // 変化の記録：確定を待つ値と、読んだ時に当たっていた、直前の使い方の始まりの日と内容。
  type Change = { state: str, use: Usage, prevDay: int, prev: Usage }
  var starts: int -> Usage
  var changes: int -> Change                                   // 始まりの日ごとの、変化の記録
  var fix: { state: str, seen: int -> Usage }                  // 訂正と、読んだ時の使い方の一覧
  var kept: bool                                               // 検査のための補助変数：変化の記録が、前の日の広さを変えなかったか

  pure val NONE: Usage = { size: -1, wrong: false }
  pure def startFor(s: int -> Usage, d: int): int = DAYS.filter(x => x <= d and s.get(x) != NONE).fold(0, (a, x) => if (x > a) x else a)
  // その日に当たる使い方：その日までに始まったもののうち、始まりが最も遅いもの。
  pure def applied(s: int -> Usage, d: int): Usage = if (startFor(s, d) == 0) NONE else s.get(startFor(s, d))

  action init = all {
    starts' = DAYS.mapBy(d => if (d == 1) { size: 4, wrong: true } else NONE),
    changes' = Set(2, 3).mapBy(_ => { state: "none", use: NONE, prevDay: 0, prev: NONE }),
    fix' = { state: "none", seen: DAYS.mapBy(_ => NONE) },
    kept' = true,
  }
  // measured なら測り直した値、そうでなければ直前の使い方から引いた値を使う。
  action readChange(d: int, measured: bool): bool = all {
    changes.get(d).state == "none",
    val p = applied(starts, d - 1)
    changes' = changes.set(d, { state: "read", prevDay: startFor(starts, d - 1), prev: p,
      use: if (measured or not(p.wrong)) { size: right(d), wrong: false } else { size: right(d) + 1, wrong: true } }),
    starts' = starts, fix' = fix, kept' = kept,
  }
  // 直前の使い方が、読んだ時と違えば拒む。拒まれた記録は、読み直して出し直せる。
  action confirmChange(d: int): bool = all {
    changes.get(d).state == "read",
    if (startFor(starts, d - 1) == changes.get(d).prevDay and applied(starts, d - 1) == changes.get(d).prev) {
      val after = starts.set(d, changes.get(d).use)
      all {
        starts' = after,
        changes' = changes.setBy(d, c => { ...c, state: "done" }),
        kept' = (kept and DAYS.filter(x => x < d).forall(x => applied(after, x) == applied(starts, x))),
      }
    } else all { starts' = starts, changes' = changes.setBy(d, c => { ...c, state: "none" }), kept' = kept },
    fix' = fix,
  }
  action readFix = all {
    fix.state == "none", fix' = { state: "read", seen: starts }, starts' = starts, changes' = changes, kept' = kept,
  }
  // 同じ誤りが入った後の使い方も一緒に直す。使い方の一覧が、読んだ時と違えば拒む。
  action confirmFix = all {
    fix.state == "read",
    if (fix.seen == starts) all {
      starts' = DAYS.mapBy(d => if (starts.get(d).wrong) { size: starts.get(d).size - 1, wrong: false } else starts.get(d)),
      fix' = { ...fix, state: "done" },
    } else all { starts' = starts, fix' = { ...fix, state: "none" } },
    changes' = changes, kept' = kept,
  }
  action stutter = all { starts' = starts, changes' = changes, fix' = fix, kept' = kept }
  action step = stepOneRate

  // 案1：対象ごとに割合を一つだけ持ち、変わったら書き換える。
  action changeAll(d: int): bool = all {
    changes.get(d).state == "read",
    val after = DAYS.mapBy(x => if (x == 1) changes.get(d).use else NONE)
    all { starts' = after, kept' = (kept and DAYS.filter(x => x < d).forall(x => applied(after, x) == applied(starts, x))) },
    changes' = changes.setBy(d, c => { ...c, state: "done" }), fix' = fix,
  }
  action stepOneRate = {
    nondet d = Set(2, 3).oneOf()
    nondet measured = Set(true, false).oneOf()
    any { readChange(d, measured), changeAll(d), readFix, confirmFix, stutter }
  }
  // 案2：変わった日から先を、すべて新しい割合にする。後の日に始まる使い方は消える。
  action changeOnward(d: int): bool = all {
    changes.get(d).state == "read",
    if (startFor(starts, d - 1) == changes.get(d).prevDay and applied(starts, d - 1) == changes.get(d).prev) all {
      starts' = DAYS.mapBy(x => if (x == d) changes.get(d).use else if (x > d) NONE else starts.get(x)),
      changes' = changes.setBy(d, c => { ...c, state: "done" }),
    } else all { starts' = starts, changes' = changes.setBy(d, c => { ...c, state: "none" }) },
    kept' = kept, fix' = fix,
  }
  action stepOnward = {
    nondet d = Set(2, 3).oneOf()
    nondet measured = Set(true, false).oneOf()
    any { readChange(d, measured), changeOnward(d), readFix, confirmFix, stutter }
  }
  // 案3：誤りを見つけた期間だけを直し、後の使い方に同じ誤りが無いかを確かめない。
  action fixFirstOnly = all {
    fix.state == "read",
    if (fix.seen == starts) all { starts' = starts.set(1, { size: 3, wrong: false }), fix' = { ...fix, state: "done" } }
    else all { starts' = starts, fix' = { ...fix, state: "none" } },
    changes' = changes, kept' = kept,
  }
  action stepFixFirstOnly = {
    nondet d = Set(2, 3).oneOf()
    nondet measured = Set(true, false).oneOf()
    any { readChange(d, measured), confirmChange(d), readFix, fixFirstOnly, stutter }
  }
  // 案4：変化を確定する時に、直前の使い方が読んだ時のままかを確かめない。
  action confirmStaleChange(d: int): bool = all {
    changes.get(d).state == "read",
    starts' = starts.set(d, changes.get(d).use), changes' = changes.setBy(d, c => { ...c, state: "done" }), kept' = kept, fix' = fix,
  }
  action stepStaleChange = {
    nondet d = Set(2, 3).oneOf()
    nondet measured = Set(true, false).oneOf()
    any { readChange(d, measured), confirmStaleChange(d), readFix, confirmFix, stutter }
  }
  // 案5：訂正を確定する時に、使い方の一覧が読んだ時のままかを確かめず、読んだ時にあった使い方だけを直す。
  action confirmStaleFix = all {
    fix.state == "read",
    starts' = DAYS.mapBy(d => if (fix.seen.get(d).wrong) { size: starts.get(d).size - 1, wrong: false } else starts.get(d)),
    fix' = { ...fix, state: "done" }, changes' = changes, kept' = kept,
  }
  action stepStaleFix = {
    nondet d = Set(2, 3).oneOf()
    nondet measured = Set(true, false).oneOf()
    any { readChange(d, measured), confirmChange(d), readFix, confirmStaleFix, stutter }
  }

  val told = Set(1).union(Set(2, 3).filter(d => changes.get(d).state == "done"))
  val rightOnceTold = fix.state == "done" implies told.forall(d => applied(starts, d).size == right(d))
  val earlierDaysKept = kept
}
