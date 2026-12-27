// 槙野が内訳を見てから、締めるか決めるまでの間に、内訳や申告した内容が変わっても、見ていない金額で確定しないか。
// 確かめる決まりと、性質の名前：
//   永続化「操作が重なったとき」 締める時に確かめた内訳と残っている件   closedAsSeen、closedAsCurrent
//   永続化「操作が重なったとき」 締める時に読んだ番号                   everyClosingStays（業務知識 状態不変条件2）
//   永続化「操作が重なったとき」 決める時に確かめた違い                 decidedAsSeen、decidedAsCurrent
//   永続化「操作が重なったとき」 同じ申告がまだ記録されていないこと     oneFilingEach
//
// どの操作も、見る一歩と、確定する一歩に分けた。間に、内訳の変更と、ほかの操作の確定が入る。
// 確定が拒まれたら、槙野は見直してからやり直せる。
// 捨てたもの：日付、理由、更正の請求。内訳と残っている件は、一つの番号で表す。0は申告の時、1は小道具を足した後、2は家賃も直した後、
// 3は、経費の行は0と同じで、残っている件だけが増えた時である。締める時は残っている件も比べ、申告と決定では経費の行だけを比べる。
//
//   quint verify "見た後に変わった内訳.qnt" --backend=tlc --invariants closedAsSeen closedAsCurrent everyClosingStays decidedAsSeen decidedAsCurrent oneFilingEach → 違反なし
//   quint test "見た後に変わった内訳.qnt" → 重なりが起きる例
module seen_then_changed {
  type Look = { busy: bool, filed: int, now: int, next: int }
  type Closing = { seen: int, content: int, current: int }
  type Decision = { seenFiled: int, seenNow: int, filed: int, now: int, currentFiled: int, currentNow: int }
  pure val CONTENTS: Set[int] = Set(0, 1, 2, 3)
  pure def lines(c: int): int = if (c == 3) 0 else c     // 経費の行だけを取り出す
  pure val TWICE: Set[int] = Set(1, 2)          // 同じ種類の、重なる二つの操作
  pure val MOST: int = 3                        // 締めた内容の数の、探索の上限。業務の上限ではない
  pure val NOTHING: Look = { busy: false, filed: 0, now: 0, next: 0 }

  var now: int                      // いまの内訳
  var filed: int                    // 申告した内容。申告する前は -1
  var closings: int -> Closing      // 番号ごとの、締めた内容
  var promised: Set[(int, int)]     // 槙野に「この番号で締めた」と返した、番号と内訳の組（検査のためだけに持つ）
  var closing: int -> Look          // 内訳を見終えて、まだ確定していない「締める」
  var deciding: Look                // 違いを見終えて、まだ確定していない「直すかを決める」
  var decided: Set[Decision]        // 決定。最後の一件だけを持つ
  var filings: int -> int           // 締めた内容の番号ごとの、申告の記録の件数
  var filing: int -> int            // 「まだ記録していない」と見終えて、まだ確定していない申告。値は締めた内容の番号、0は無し

  action init = all {
    now' = 0, filed' = -1, closings' = Map(), promised' = Set(), closing' = TWICE.mapBy(_ => NOTHING), deciding' = NOTHING,
    decided' = Set(), filings' = Map(), filing' = TWICE.mapBy(_ => 0),
  }
  action keepClosing = all { closings' = closings, promised' = promised, closing' = closing }
  action keepDeciding = all { deciding' = deciding, decided' = decided }
  action keepFiling = all { filed' = filed, filings' = filings, filing' = filing }

  action change(c: int): bool = all { c != now, now' = c, keepClosing, keepDeciding, keepFiling }

  action lookToClose(p: int): bool = all {
    not(closing.get(p).busy), promised.size() < MOST,
    closing' = closing.set(p, { busy: true, filed: filed, now: now, next: closings.keys().size() + 1 }),
    closings' = closings, promised' = promised, now' = now, keepDeciding, keepFiling,
  }
  // 確定の時点の内訳が、見た内訳と同じ時だけ締める。番号は、確定の時点の次の番号にする。
  action close(p: int): bool = {
    val look = closing.get(p)
    val ok = look.now == now
    val no = closings.keys().size() + 1
    val content = now
    // 最後に締めた内容と同じなら、新しく足さず、その番号を返す。
    val same = closings.keys().size() > 0 and closings.get(closings.keys().size()).content == content
    all {
      look.busy, promised.size() < MOST, closing' = closing.set(p, NOTHING),
      closings' = if (ok and not(same)) closings.put(no, { seen: look.now, content: content, current: now }) else closings,
      promised' = if (ok) promised.union(Set((if (same) closings.keys().size() else no, content))) else promised,
      now' = now, keepDeciding, keepFiling,
    }
  }

  action lookToDecide = all {
    not(deciding.busy), filed != -1, filed != lines(now), deciding' = { busy: true, filed: filed, now: lines(now), next: 0 }, decided' = decided,
    now' = now, keepClosing, keepFiling,
  }
  // 確定の時点の違いが、見た違いと同じ時だけ決める。
  action decide: bool = {
    val ok = deciding.filed == filed and deciding.now == lines(now)
    val target = (filed, lines(now))
    all {
      deciding.busy, deciding' = NOTHING,
      decided' = if (ok) Set({ seenFiled: deciding.filed, seenNow: deciding.now, filed: target._1, now: target._2, currentFiled: filed, currentNow: lines(now) }) else decided,
      now' = now, keepClosing, keepFiling,
    }
  }

  // 一度の申告を、応答が届かなかった槙野がもう一度記録しようとすることがある。同じ締めた内容を使った申告は、ここでは一度だけとする。
  action lookToFile(p: int, no: int): bool = all {
    filing.get(p) == 0, closings.keys().contains(no), not(filings.keys().contains(no)), filing' = filing.set(p, no),
    filed' = filed, filings' = filings, now' = now, keepClosing, keepDeciding,
  }
  action file(p: int): bool = {
    val no = filing.get(p)
    val ok = not(filings.keys().contains(no))
    all {
      no != 0, filing' = filing.set(p, 0),
      filings' = if (ok) filings.put(no, (if (filings.keys().contains(no)) filings.get(no) else 0) + 1) else filings,
      filed' = if (ok) lines(closings.get(no).content) else filed,
      now' = now, keepClosing, keepDeciding,
    }
  }
  action stutter = all { now' = now, keepClosing, keepDeciding, keepFiling }

  action step = {
    nondet c = CONTENTS.oneOf()
    nondet p = TWICE.oneOf()
    nondet no = 1.to(MOST).oneOf()
    any { change(c), lookToClose(p), close(p), lookToDecide, decide, lookToFile(p, no), file(p), stutter }
  }

  val rows = closings.keys().map(n => closings.get(n))
  val closedAsSeen = rows.forall(r => r.content == r.seen)
  val closedAsCurrent = rows.forall(r => r.content == r.current)
  val everyClosingStays = promised.forall(p => closings.keys().contains(p._1) and closings.get(p._1).content == p._2)
  val decidedAsSeen = decided.forall(d => d.filed == d.seenFiled and d.now == d.seenNow)
  val decidedAsCurrent = decided.forall(d => d.filed == d.currentFiled and d.now == d.currentNow)
  val oneFilingEach = filings.keys().forall(n => filings.get(n) == 1)

  // 締め、申告し、小道具の違いを見て決める。
  run ordinaryTest =
    init.then(lookToClose(1)).then(close(1)).then(lookToFile(1, 1)).then(file(1)).then(change(1)).then(lookToDecide).then(decide)
      .expect(filed == 0 and decided.exists(d => d.filed == 0 and d.now == 1))
  // 締める前に内訳が変わる。拒まれ、見直してから締める。
  run changedWhileClosingTest =
    init.then(lookToClose(1)).then(change(1)).then(close(1)).expect(closings.keys().size() == 0)
      .then(lookToClose(1)).then(close(1)).expect(closings.get(1).content == 1)
  // 締める前に、残っている件だけが増える。経費の合計は同じでも拒む。
  run leftoverWhileClosingTest =
    init.then(lookToClose(1)).then(change(3)).then(close(1)).expect(closings.keys().size() == 0)
  // 二つの「締める」が、同じ内訳を見て重なる。締めた内容は一つだけ増える。
  run closedTogetherTest =
    init.then(lookToClose(1)).then(lookToClose(2)).then(close(1)).then(close(2)).expect(closings.keys().size() == 1 and promised == Set((1, 0)))
  // 小道具の違いを見て決める間に、家賃の誤りも加わる。拒まれる。
  run changedWhileDecidingTest =
    init.then(lookToClose(1)).then(close(1)).then(lookToFile(1, 1)).then(file(1)).then(change(1)).then(lookToDecide).then(change(2)).then(decide)
      .expect(decided == Set())
  // 違いを見て決める間に、修正申告の記録が先に確定する。拒まれる。
  run filedWhileDecidingTest =
    init.then(lookToClose(1)).then(close(1)).then(lookToFile(1, 1)).then(file(1)).then(change(1)).then(lookToClose(1)).then(close(1))
      .then(lookToDecide).then(lookToFile(1, 2)).then(file(1)).then(decide).expect(filed == 1 and decided == Set())
  // 同じ申告の記録が二つ重なる。一件だけ残る。
  run filedTwiceTest =
    init.then(lookToClose(1)).then(close(1)).then(lookToFile(1, 1)).then(lookToFile(2, 1)).then(file(1)).then(file(2)).expect(filings.get(1) == 1)
}
