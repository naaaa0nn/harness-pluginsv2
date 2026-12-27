// 槙野が内訳や違いを見てから、締めるか、言葉を書き留めるまでの間に、内訳や申告に使った内容が変わっても、見ていない金額が残らないか。
// 確かめる決まりと、性質の名前：
//   永続化「操作が重なったとき」 締める時に確かめた内訳と残っている件   closedAsSeen、closedAsCurrent
//   永続化「操作が重なったとき」 締める時に読んだ番号                   everyClosingStays（業務知識 状態不変条件2）
//   永続化「操作が重なったとき」 言葉を書き留める時に見ていた違い       notedAsSeen
//   永続化「操作が重なったとき」 同じ言葉がまだ残っていないこと         notedOnce
//
// どの操作も、見る一歩と、確定する一歩に分けた。間に、内訳の変更と、ほかの操作の確定が入る。
// 締めることが拒まれたら、槙野は見直してからやり直せる。書き留めた言葉は、拒まない。
// 捨てたもの：日付、根拠、言葉の中身。内訳と残っている件は、一つの番号で表す。0は申告の時、1は小道具を足した後、2は家賃も直した後、
// 3は、経費の行は0と同じで、残っている件だけが増えた時である。締める時は残っている件も比べ、違いでは経費の行だけを比べる。
//
//   quint verify "見た後に変わった内訳.qnt" --backend=tlc --invariants closedAsSeen closedAsCurrent everyClosingStays notedAsSeen notedOnce → 違反なし
//   quint test "見た後に変わった内訳.qnt" → 重なりが起きる例
module seen_then_changed {
  type Look = { busy: bool, filed: int, now: int }
  type Closing = { seen: int, content: int, current: int }
  type Note = { seenFiled: int, seenNow: int, filed: int, now: int }
  pure val CONTENTS: Set[int] = Set(0, 1, 2, 3)
  pure def lines(c: int): int = if (c == 3) 0 else c     // 経費の行だけを取り出す
  pure val TWICE: Set[int] = Set(1, 2)          // 重なる二つの「締める」
  pure val MOST: int = 3                        // 締めた内容の数の、探索の上限。業務の上限ではない
  pure val NOTHING: Look = { busy: false, filed: 0, now: 0 }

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
    closing' = closing.set(p, { ...NOTHING, busy: true, now: now }),
    closings' = closings, promised' = promised, now' = now, filed' = filed, keepNoting,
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
      now' = now, filed' = filed, keepNoting,
    }
  }

  action lookToNote = all {
    not(noting.busy), filed != -1, filed != lines(now), noting' = { ...NOTHING, busy: true, filed: filed, now: lines(now) }, noted' = [],
    now' = now, filed' = filed, keepClosing,
  }
  // 見ていた違いを、見ていたとおりに写して残す。内訳が変わっていても拒まない。
  // 応答が届かなければ（lost）、同じ言葉がもう一度届く。もう残っていれば、足さない。
  action note(lost: bool): bool = all {
    noting.busy, noting' = if (lost) noting else NOTHING,
    noted' = if (noted.length() > 0) noted else noted.append({ seenFiled: noting.filed, seenNow: noting.now, filed: noting.filed, now: noting.now }),
    now' = now, filed' = filed, keepClosing,
  }
  action stutter = all { now' = now, filed' = filed, keepClosing, keepNoting }
  action step = {
    nondet c = CONTENTS.oneOf()
    nondet p = TWICE.oneOf()
    nondet no = 1.to(MOST).oneOf()
    nondet lost = Set(true, false).oneOf()
    any { change(c), file(no), lookToClose(p), close(p), lookToNote, note(lost), stutter }
  }

  val rows = closings.keys().map(n => closings.get(n))
  val closedAsSeen = rows.forall(r => r.content == r.seen)
  val closedAsCurrent = rows.forall(r => r.content == r.current)
  val everyClosingStays = promised.forall(p => closings.keys().contains(p._1) and closings.get(p._1).content == p._2)
  val notedAsSeen = noted.indices().map(i => noted[i]).forall(d => d.filed == d.seenFiled and d.now == d.seenNow)
  val notedOnce = noted.length() <= 1

  // 締め、申告し、小道具の違いを見て言葉を書き留める。
  run ordinaryTest =
    init.then(lookToClose(1)).then(close(1)).then(file(1)).then(change(1)).then(lookToNote).then(note(false))
      .expect(filed == 0 and noted.indices().map(i => noted[i]).exists(d => d.filed == 0 and d.now == 1))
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
  // 小道具の違いを見て書いている間に、家賃の誤りも加わる。言葉は、小道具だけの違いと一緒に残る。
  run changedWhileNotingTest =
    init.then(lookToClose(1)).then(close(1)).then(file(1)).then(change(1)).then(lookToNote).then(change(2)).then(note(false))
      .expect(now == 2 and noted.indices().map(i => noted[i]).forall(d => d.now == 1))
  // 言葉を残した後、応答が届かずに、もう一度届く。一つだけ残る。
  run notedAgainTest =
    init.then(lookToClose(1)).then(close(1)).then(file(1)).then(change(1)).then(lookToNote).then(note(true)).then(note(false))
      .expect(noted.length() == 1)
}
