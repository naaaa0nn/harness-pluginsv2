// 空きの判定の重なり.qnt の決まりを、一つずつ変える。plan が、変えた決まりの名前である。変えない plan は asAgreed で、今の決まりと同じに動く。
module room_overlap_before {
  pure val HOLDERS: Set[str] = Set("A", "B", "C")   // 三人が、2回入れる券を一枚ずつ持つ
  type State = { left: int, inside: bool, last: str }   // 記録での残り、中にいるか、最後の入場で入った人

  var cap: int                 // 売ると決めた人数。3なら売り切れ、4なら一人ぶん余る
  var rec: str -> State        // 持ち主ごとの記録。別の人だったと決めた入場は、除いてある
  var strays: int              // 別の人だったと決めた入場のうち、退場の記録が無いもの
  var here: str -> bool        // 持ち主が、本当に中にいるか
  var others: str -> int       // その券で入った別の人が、本当に中にいる人数
  var desk: str -> str         // 窓口係の操作。"none" か "room"（空きがあると読んだ）
  var wronglyRefused: bool

  var plan: str                // 変えた決まり

  def mayCome(r: str -> State): int = HOLDERS.filter(h => r.get(h).inside or r.get(h).left > 0).size()
  // 別の人だったと決めた後の記録。使った1回が戻り、中にいる記録は消え、別の人の一人が増える。
  def afterDecision(h: str): str -> State = rec.setBy(h, s => { left: s.left + 1, inside: false, last: "none" })
  def room(h: str): bool = mayCome(afterDecision(h)) + strays + 1 <= cap
  def bodies: int = HOLDERS.filter(h => here.get(h)).size() + HOLDERS.fold(0, (n, h) => n + others.get(h))
  def otherFirst(h: str): bool = rec.get(h).inside and rec.get(h).last == "other"

  action init = {
    nondet c = Set(3, 4, 5).oneOf()
    nondet p = PLANS.oneOf()
    initWith(c, p)
  }
  action initWith(c: int, p: str): bool = all {
    cap' = c, rec' = HOLDERS.mapBy(_ => { left: 2, inside: false, last: "none" }), strays' = 0, here' = HOLDERS.mapBy(_ => false), others' = HOLDERS.mapBy(_ => 0),
    desk' = HOLDERS.mapBy(_ => "none"), wronglyRefused' = false, plan' = p,
  }
  action keep = all { cap' = cap, plan' = plan }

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
    val ok = otherFirst(h) and if (plan == "roomAsRead") true else if (plan == "holdsRoom") mayCome(afterDecision(h)) + strays + 1 + HOLDERS.filter(o => o != h and desk.get(o) == "room").size() <= cap else room(h)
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
    here' = if (who == "holder" and not(plan == "turnsBack" and kept)) here.set(h, false) else here, others' = if (who == "other") others.setBy(h, n => n - 1) else others,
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

  // 変えた決まり。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "roomAsRead", "holdsRoom", "turnsBack")
  action stepAsAgreed = all { plan == "asAgreed", step }       // 決まりを変えない。どの性質も通る
  action stepRoomAsRead = all { plan == "roomAsRead", step }   // 空きを、確定の時に判定し直さない
  action stepHoldsRoom = all { plan == "holdsRoom", step }     // 空きを読んだだけの人の分も、空きから引く
  action stepTurnsBack = all { plan == "turnsBack", step }     // 退場を記録した持ち主が、出ずに引き返す
}
