// 使い方の変化と、測り間違いの訂正を、どの順で記録しても、どの日にも正しい割合が当たるか（直した後）。
// 確かめる決まりと性質：
//   家事按分の割合の業務知識「その日に当たる使い方」「使い方が変わったことを記録する」、状態不変条件1 → rightOnceTold、earlierDaysKept
//   家事按分の割合の業務知識「使い方の誤りを直す」、事業分の決定の永続化「操作が重なったとき」 → rightOnceTold
//
// 日は1、2、3の三つに縮める。2日目と3日目に、仕事に使う広さが1㎡ずつ減る。正しい広さは3、2、1㎡である。
// 初めの測定は、押し入れの1㎡を含む誤りだった。2日目と3日目の広さは、前の広さから引いて求めるか、測り直して求める。
// 前の広さから引いた値には、同じ誤りが入る。測り直しで押し入れに気づいた後に、訂正する。
// 変化の記録も訂正も、「読む」と「確定する」の二歩に分け、間にほかの操作が確定する。
//
// 捨てたもの：金額、対象の違い、始まりの日の訂正、使い方の取り消し。
//
//   rightOnceTold    訂正が済めば、変化を記録した日には、正しい広さが当たる
//   earlierDaysKept  変化を記録しても、変わった日より前の広さは変わらない
//
//   quint verify "使い方の変化と訂正の順序.qnt" --backend=tlc --invariants rightOnceTold earlierDaysKept → 違反なし
//   quint test "使い方の変化と訂正の順序.qnt" → 前件に届く例
module usage_order {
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
  action step = {
    nondet d = Set(2, 3).oneOf()
    nondet measured = Set(true, false).oneOf()
    any { readChange(d, measured), confirmChange(d), readFix, confirmFix, stutter }
  }

  val told = Set(1).union(Set(2, 3).filter(d => changes.get(d).state == "done"))
  val rightOnceTold = fix.state == "done" implies told.forall(d => applied(starts, d).size == right(d))
  val earlierDaysKept = kept

  // 前件に届く例
  // 普通の順：訂正してから、二つの変化を順に記録する。
  run fixThenChangesTest =
    init.then(readFix).then(confirmFix).then(readChange(2, false)).then(confirmChange(2)).then(readChange(3, false)).then(confirmChange(3))
      .expect(applied(starts, 1).size == 3 and applied(starts, 2).size == 2 and applied(starts, 3).size == 1)
  // 遅い日の変化を先に記録し、早い日の変化を後から記録しても、遅い日の広さは残る。BDD-BUSINESS-SHARE-017。
  run laterFirstTest =
    init.then(readChange(3, true)).then(confirmChange(3)).then(readChange(2, true)).then(confirmChange(2))
      .expect(applied(starts, 2).size == 2 and applied(starts, 3).size == 1)
  // 早い日の変化を読んでから確定するまでに、遅い日の変化が確定する。早い日の変化も成り立つ。BDD-BUSINESS-SHARE-028。
  run laterBetweenTest =
    init.then(readFix).then(confirmFix).then(readChange(2, true)).then(readChange(3, true)).then(confirmChange(3)).then(confirmChange(2))
      .expect(changes.get(2).state == "done" and applied(starts, 2).size == 2 and applied(starts, 3).size == 1)
  // 誤りを引き継いだ変化を記録した後に、訂正する。BDD-BUSINESS-SHARE-013。
  run changeThenFixTest =
    init.then(readChange(2, false)).then(confirmChange(2)).then(readFix).then(confirmFix)
      .expect(applied(starts, 1).size == 3 and applied(starts, 2).size == 2 and told.contains(2))
  // 訂正が、変化の記録の間に確定する。変化は拒まれ、出し直すと正しい広さになる。BDD-BUSINESS-SHARE-023。
  run fixBetweenTest =
    init.then(readChange(2, false)).then(readFix).then(confirmFix).then(confirmChange(2))
      .expect(changes.get(2).state == "none" and starts.get(2) == NONE)
      .then(readChange(2, false)).then(confirmChange(2)).expect(applied(starts, 2).size == 2)
  // 変化が、訂正の間に確定する。訂正は拒まれる。BDD-BUSINESS-SHARE-022。
  run changeBetweenTest =
    init.then(readFix).then(readChange(2, false)).then(confirmChange(2)).then(confirmFix)
      .expect(fix.state == "none" and starts.get(1).size == 4)
}
