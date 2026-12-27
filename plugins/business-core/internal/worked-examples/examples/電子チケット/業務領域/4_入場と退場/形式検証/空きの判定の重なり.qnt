// 人が倒れる危険のあるエリアの一つの入口で、窓口係の二つの操作が重なっても、中の人数が、売ると決めた人数を超えないか。
// 決まり：入場と退場の業務知識の「中に空きがあるか」「運営が探して入れる」と、永続化の「操作が重なったとき」。
// 窓口係は、空きを読んでから、入場を確定する。二人の持ち主が、どちらも別の人に先に入られている場合を含む。
//   withinCapacity       中にいる人数が、売ると決めた人数を超えない
//   neverRefusedWithRoom 確定の時に空きがあり、残りもある持ち主を断らない
module room_overlap {
  pure val HOLDERS: Set[str] = Set("A", "B", "C")   // 三人が、2回入れる券を一枚ずつ持つ
  type State = { left: int, inside: bool, last: str }   // 記録での残り、中にいるか、最後の入場で入った人

  var cap: int                 // 売ると決めた人数。3なら売り切れ、4なら一人ぶん余る
  var rec: str -> State        // 持ち主ごとの記録。別の人だったと決めた入場は、除いてある
  var strays: int              // 別の人だったと決めた入場のうち、退場の記録が無いもの
  var here: str -> bool        // 持ち主が、本当に中にいるか
  var others: str -> int       // その券で入った別の人が、本当に中にいる人数
  var desk: str -> str         // 窓口係の操作。"none" か "room"（空きがあると読んだ）
  var wronglyRefused: bool

  def mayCome(r: str -> State): int = HOLDERS.filter(h => r.get(h).inside or r.get(h).left > 0).size()
  // 別の人だったと決めた後の記録。使った1回が戻り、中にいる記録は消え、別の人の一人が増える。
  def afterDecision(h: str): str -> State = rec.setBy(h, s => { left: s.left + 1, inside: false, last: "none" })
  def room(h: str): bool = mayCome(afterDecision(h)) + strays + 1 <= cap
  def bodies: int = HOLDERS.filter(h => here.get(h)).size() + HOLDERS.fold(0, (n, h) => n + others.get(h))
  def otherFirst(h: str): bool = rec.get(h).inside and rec.get(h).last == "other"

  action init = {
    nondet c = Set(3, 4, 5).oneOf()
    initWith(c)
  }
  action initWith(c: int): bool = all {
    cap' = c, rec' = HOLDERS.mapBy(_ => { left: 2, inside: false, last: "none" }), strays' = 0, here' = HOLDERS.mapBy(_ => false), others' = HOLDERS.mapBy(_ => 0),
    desk' = HOLDERS.mapBy(_ => "none"), wronglyRefused' = false,
  }
  action keep = all { cap' = cap }

  // 記録で外にいて残りがあれば、入る。端末が取り違えれば、別の人も入る。
  action enter(h: str, who: str): bool = all {
    rec.get(h).left > 0, not(rec.get(h).inside), who == "holder" implies not(here.get(h)) and desk.get(h) == "none",
    rec' = rec.setBy(h, s => { left: s.left - 1, inside: true, last: who }),
    here' = if (who == "holder") here.set(h, true) else here, others' = if (who == "other") others.setBy(h, n => n + 1) else others,
    strays' = strays, desk' = desk, wronglyRefused' = wronglyRefused, keep,
  }
  // 最後の入場で入って外に出た持ち主の、落ちた退場を補い、続けて入れる。
  action helpIn(h: str): bool = all {
    not(here.get(h)), rec.get(h).inside, rec.get(h).last == "holder", rec.get(h).left > 0, desk.get(h) == "none",
    rec' = rec.setBy(h, s => { left: s.left - 1, inside: true, last: "holder" }), here' = here.set(h, true),
    others' = others, strays' = strays, desk' = desk, wronglyRefused' = wronglyRefused, keep,
  }
  // 窓口係が、先の入場を別の人だったと決め、空きを読む。
  action readRoom(h: str): bool = all {
    not(here.get(h)), otherFirst(h), desk.get(h) == "none", room(h),
    desk' = desk.set(h, "room"), rec' = rec, strays' = strays, here' = here, others' = others, wronglyRefused' = wronglyRefused, keep,
  }
  // 確定する。残り、居場所、空きを、確定の時の記録で判定し直す。決定と入場を一緒に残す。
  action confirm(h: str): bool = {
    val ok = otherFirst(h) and room(h)
    all {
      desk.get(h) == "room", desk' = desk.set(h, "none"),
      rec' = if (ok) afterDecision(h).setBy(h, s => { left: s.left - 1, inside: true, last: "holder" }) else rec,
      strays' = if (ok) strays + 1 else strays, here' = if (ok) here.set(h, true) else here, others' = others,
      wronglyRefused' = (wronglyRefused or (not(ok) and otherFirst(h) and room(h))), keep,
    }
  }
  // 出る。最後の入場で入った人なら退場を記録する。落ちることもある。別の人だったと決めた人の退場は、記録しない。
  action leave(h: str, who: str, kept: bool): bool = all {
    if (who == "holder") here.get(h) else others.get(h) > 0, kept implies rec.get(h).inside and rec.get(h).last == who,
    here' = if (who == "holder") here.set(h, false) else here, others' = if (who == "other") others.setBy(h, n => n - 1) else others,
    rec' = if (kept) rec.setBy(h, s => { left: s.left, inside: false, last: s.last }) else rec,
    strays' = strays, desk' = desk, wronglyRefused' = wronglyRefused, keep,
  }
  action step = {
    nondet h = HOLDERS.oneOf()
    nondet who = Set("holder", "other").oneOf()
    nondet kept = Set(true, false).oneOf()
    any { enter(h, who), helpIn(h), readRoom(h), confirm(h), leave(h, who, kept) }
  }

  val withinCapacity = bodies <= cap
  val neverRefusedWithRoom = not(wronglyRefused)

  // 場面に届いた例
  // 一人ぶんだけ空いている時に、二つの操作が、どちらも空きがあると読む。先に確定した一人だけが入る。
  run bothReadRoomTest =
    initWith(4).then(enter("A", "other")).then(enter("B", "other")).then(readRoom("A")).then(readRoom("B")).then(confirm("A")).expect(here.get("A") and strays == 1)
      .then(confirm("B")).expect(not(here.get("B")) and not(wronglyRefused) and bodies == 3)
  // 空きが二人ぶんあれば、重なっても二人とも入れる。
  run bothEnterTest =
    initWith(5).then(enter("A", "other")).then(enter("B", "other")).then(readRoom("A")).then(readRoom("B")).then(confirm("A")).then(confirm("B")).expect(here.get("A") and here.get("B") and bodies == 4)
  // 空きを読んだ後に別の人が出た記録が残れば、窓口係の決定は要らない。持ち主は、そのまま入れる。
  run otherLeftTest =
    initWith(4).then(enter("A", "other")).then(readRoom("A")).then(leave("A", "other", true)).then(confirm("A")).expect(not(here.get("A")) and not(wronglyRefused)).then(enter("A", "holder")).expect(bodies == 1)
}
