// 槙野が内訳を見てから、締めるか決めるまでの間に、内訳や申告した内容が変わっても、見ていない金額で確定しないか（条件を外したもの）。
// 状態、数、捨てたもの、性質と決まりの対応は「見た後に変わった内訳.qnt」と同じである。確定の時点で確かめることを一つだけやめた七つの案を並べる。
//
//   quint run "見た後に変わった内訳_直す前.qnt" --step=stepCloseLatest --invariant=closedAsSeen
//     → 違反。変わった後の内訳で黙って締めると、槙野が見ていない合計が、申告に使う金額になる。
//   quint run "見た後に変わった内訳_直す前.qnt" --step=stepCloseAsRead --invariant=closedAsCurrent
//     → 違反。見た時の内訳のまま締めると、締めた時の正しい内訳と違う。
//   quint run "見た後に変わった内訳_直す前.qnt" --step=stepNumberAsRead --invariant=everyClosingStays
//     → 違反。二つの締める操作が同じ番号を使うと、先に締めた内容が消える（状態不変条件2）。
//   quint run "見た後に変わった内訳_直す前.qnt" --step=stepDecideLatest --invariant=decidedAsSeen
//     → 違反。小道具の違いを見て決めた「直さない」が、見ていない家賃の違いにも及ぶ。
//   quint run "見た後に変わった内訳_直す前.qnt" --step=stepDecideAsRead --invariant=decidedAsCurrent
//     → 違反。もう無い違いについて決めたことが、最後の決定として残る。
//   quint run "見た後に変わった内訳_直す前.qnt" --step=stepFileAsRead --invariant=oneFilingEach
//     → 違反。一度の申告を、二度記録する。
//   quint run "見た後に変わった内訳_直す前.qnt" --step=stepLinesOnly --invariant=closedAsSeen
//     → 違反。残っている件だけが増えたことを、槙野が見ないまま締める。
module seen_then_changed_before {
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
  // 案1は変わった後の内訳で、案2は見た時の内訳のまま締める。案3は、見た時に決めた番号を使う。
  action close(p: int, m: str): bool = {
    val look = closing.get(p)
    val ok = Set("案1", "案2").contains(m) or look.now == now or (m == "案7" and lines(look.now) == lines(now))
    val no = if (m == "案3") look.next else closings.keys().size() + 1
    val content = if (m == "案2") look.now else now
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
  // 案4は変わった後の違いに、案5は見た時の違いに決定を当てる。
  action decide(m: str): bool = {
    val ok = Set("案4", "案5").contains(m) or (deciding.filed == filed and deciding.now == lines(now))
    val target = if (m == "案5") (deciding.filed, deciding.now) else (filed, lines(now))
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
  action file(p: int, m: str): bool = {
    val no = filing.get(p)
    val ok = m == "案6" or not(filings.keys().contains(no))
    all {
      no != 0, filing' = filing.set(p, 0),
      filings' = if (ok) filings.put(no, (if (filings.keys().contains(no)) filings.get(no) else 0) + 1) else filings,
      filed' = if (ok) lines(closings.get(no).content) else filed,
      now' = now, keepClosing, keepDeciding,
    }
  }
  action stutter = all { now' = now, keepClosing, keepDeciding, keepFiling }

  action stepWith(m: str): bool = {
    nondet c = CONTENTS.oneOf()
    nondet p = TWICE.oneOf()
    nondet no = 1.to(MOST).oneOf()
    any { change(c), lookToClose(p), close(p, m), lookToDecide, decide(m), lookToFile(p, no), file(p, m), stutter }
  }
  action step = stepCloseLatest
  // 案1：内訳が変わっていても、確定の時点の内訳で締める。
  action stepCloseLatest = stepWith("案1")
  // 案2：内訳が変わっていても、見た時の内訳で締める。
  action stepCloseAsRead = stepWith("案2")
  // 案3：締めた内容の番号を、見た時に決める。
  action stepNumberAsRead = stepWith("案3")
  // 案4：違いが変わっていても、確定の時点の違いに決定を当てる。
  action stepDecideLatest = stepWith("案4")
  // 案5：違いが変わっていても、見た時の違いに決定を当てる。
  action stepDecideAsRead = stepWith("案5")
  // 案6：同じ申告がもう記録されたかを、確定の時点で確かめない。
  action stepFileAsRead = stepWith("案6")
  // 案7：締める時に、経費の行だけを確かめ、残っている件が変わったことを見ない。
  action stepLinesOnly = stepWith("案7")

  val rows = closings.keys().map(n => closings.get(n))
  val closedAsSeen = rows.forall(r => r.content == r.seen)
  val closedAsCurrent = rows.forall(r => r.content == r.current)
  val everyClosingStays = promised.forall(p => closings.keys().contains(p._1) and closings.get(p._1).content == p._2)
  val decidedAsSeen = decided.forall(d => d.filed == d.seenFiled and d.now == d.seenNow)
  val decidedAsCurrent = decided.forall(d => d.filed == d.currentFiled and d.now == d.currentNow)
  val oneFilingEach = filings.keys().forall(n => filings.get(n) == 1)
}
