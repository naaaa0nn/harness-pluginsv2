// 槙野が見た後に内訳や申告に使った内容が変わる時、確定の時点で確かめることを一つだけやめると、何が起きるか。
// 状態、数、捨てたもの、性質と決まりの対応は「見た後に変わった内訳.qnt」と同じである。
//
//   quint verify "見た後に変わった内訳_直す前.qnt" --backend=tlc --step=stepCloseLatest --invariants closedAsSeen
//     → 違反。変わった後の内訳で黙って締めると、槙野が見ていない合計が、申告に使う金額になる。
//   quint verify "見た後に変わった内訳_直す前.qnt" --backend=tlc --step=stepCloseAsRead --invariants closedAsCurrent
//     → 違反。見た時の内訳のまま締めると、締めた時の正しい内訳と違う。
//   quint verify "見た後に変わった内訳_直す前.qnt" --backend=tlc --step=stepNumberAsRead --invariants everyClosingStays
//     → 違反。二つの締める操作が同じ番号を使うと、先に締めた内容が消える。
//   quint verify "見た後に変わった内訳_直す前.qnt" --backend=tlc --step=stepLinesOnly --invariants closedAsSeen
//     → 違反。残っている件だけが増えたことを、槙野が見ないまま締める。
//   quint verify "見た後に変わった内訳_直す前.qnt" --backend=tlc --step=stepNoteLatest --invariants notedAsSeen
//     → 違反。小道具の違いを見て書いた言葉が、見ていない家賃の違いに付く。
//   quint verify "見た後に変わった内訳_直す前.qnt" --backend=tlc --step=stepNoteTwice --invariants notedOnce
//     → 違反。応答が届かずに送り直した言葉が、二つ残る。
module seen_then_changed_before {
  type Look = { busy: bool, filed: int, now: int, next: int }
  type Closing = { seen: int, content: int, current: int }
  type Note = { seenFiled: int, seenNow: int, filed: int, now: int }
  pure val CONTENTS: Set[int] = Set(0, 1, 2, 3)
  pure def lines(c: int): int = if (c == 3) 0 else c     // 経費の行だけを取り出す
  pure val TWICE: Set[int] = Set(1, 2)          // 重なる二つの「締める」
  pure val MOST: int = 3                        // 締めた内容の数の、探索の上限。業務の上限ではない
  pure val NOTHING: Look = { busy: false, filed: 0, now: 0, next: 0 }

  var now: int                      // いまの内訳
  var filed: int                    // 申告に使った内容。申告する前は -1
  var closings: int -> Closing      // 番号ごとの、締めた内容
  var promised: Set[(int, int)]     // 槙野に「この番号で締めた」と返した、番号と内訳の組（検査のためだけに持つ）
  var closing: int -> Look          // 内訳を見終えて、まだ確定していない「締める」
  var noting: Look                  // 違いを見終えて、まだ残していない言葉
  var noted: List[Note]             // 最後に書き始めた言葉の、残った行。同じ言葉が二つ残れば、二つになる

  action init = all {
    now' = 0, filed' = -1, closings' = Map(), promised' = Set(), closing' = TWICE.mapBy(_ => NOTHING), noting' = NOTHING, noted' = [],
  }
  action keepClosing = all { closings' = closings, promised' = promised, closing' = closing }
  action keepNoting = all { noting' = noting, noted' = noted }

  action change(c: int): bool = all { c != now, now' = c, filed' = filed, keepClosing, keepNoting }
  // 申告に使った内容を、記録するか、入れ直す。重なりは「申告に使った内容の入れ直しの重なり.qnt」で調べる。
  action file(no: int): bool = all { closings.keys().contains(no), filed' = lines(closings.get(no).content), now' = now, keepClosing, keepNoting }

  action lookToClose(p: int): bool = all {
    not(closing.get(p).busy), promised.size() < MOST,
    closing' = closing.set(p, { ...NOTHING, busy: true, now: now, next: closings.keys().size() + 1 }),
    closings' = closings, promised' = promised, now' = now, filed' = filed, keepNoting,
  }
  // 今の決まりは「同じ時だけ」締める。m で、やめる確かめ方を選ぶ。
  action close(p: int, m: str): bool = {
    val look = closing.get(p)
    val ok = Set("latest", "asRead").contains(m) or look.now == now or (m == "linesOnly" and lines(look.now) == lines(now))
    val no = if (m == "number") look.next else closings.keys().size() + 1
    val content = if (m == "asRead") look.now else now
    // 最後に締めた内容と同じなら、新しく足さず、その番号を返す。
    val same = closings.keys().size() > 0 and closings.get(closings.keys().size()).content == content
    all {
      look.busy, promised.size() < MOST, closing' = closing.set(p, NOTHING),
      closings' = if (ok and not(same)) closings.put(no, { seen: look.now, content: content, current: now }) else closings,
      promised' = if (ok) promised.union(Set((if (same) closings.keys().size() else no, content))) else promised,
      now' = now, filed' = filed, keepNoting,
    }
  }

  action lookToNote = all {
    not(noting.busy), filed != -1, filed != lines(now), noting' = { ...NOTHING, busy: true, filed: filed, now: lines(now) }, noted' = [],
    now' = now, filed' = filed, keepClosing,
  }
  // m が noteLatest なら、残す時点の違いに言葉を付ける。
  action note(m: str, lost: bool): bool = all {
    noting.busy, noting' = if (lost) noting else NOTHING,
    noted' = if (noted.length() > 0 and m != "noteTwice") noted else noted.append({ seenFiled: noting.filed, seenNow: noting.now, filed: if (m == "noteLatest") filed else noting.filed, now: if (m == "noteLatest") lines(now) else noting.now }),
    now' = now, filed' = filed, keepClosing,
  }
  action stutter = all { now' = now, filed' = filed, keepClosing, keepNoting }
  action stepWith(m: str): bool = {
    nondet c = CONTENTS.oneOf()
    nondet p = TWICE.oneOf()
    nondet no = 1.to(MOST).oneOf()
    nondet lost = Set(true, false).oneOf()
    any { change(c), file(no), lookToClose(p), close(p, m), lookToNote, note(m, lost), stutter }
  }
  // 内訳が変わっていても、確定の時点の内訳で締める。
  action stepCloseLatest = stepWith("latest")
  // 内訳が変わっていても、見た時の内訳で締める。
  action stepCloseAsRead = stepWith("asRead")
  // 締めた内容の番号を、見た時に決める。
  action stepNumberAsRead = stepWith("number")
  // 締める時に、経費の行だけを確かめ、残っている件が変わったことを見ない。
  action stepLinesOnly = stepWith("linesOnly")
  // 言葉を、残す時点の違いに付ける。
  action stepNoteLatest = stepWith("noteLatest")
  // もう残っているかを確かめずに、言葉を足す。
  action stepNoteTwice = all { noted.length() < 3, stepWith("noteTwice") }
  action step = stepCloseLatest

  val rows = closings.keys().map(n => closings.get(n))
  val closedAsSeen = rows.forall(r => r.content == r.seen)
  val closedAsCurrent = rows.forall(r => r.content == r.current)
  val everyClosingStays = promised.forall(p => closings.keys().contains(p._1) and closings.get(p._1).content == p._2)
  val notedAsSeen = noted.indices().map(i => noted[i]).forall(d => d.filed == d.seenFiled and d.now == d.seenNow)
  val notedOnce = noted.length() <= 1
}
