// 別の人に先に入られた持ち主を、残りの回数まで入れられ、人が倒れる危険のあるエリアでは、中の人数が売ると決めた人数を超えないか。
// 決まり：入場と退場の業務知識の「運営が探して入れる」「この入口での残り」「退場する」「退場を補う」。
//   holderWithinListed   持ち主が本当に入った回数が、名簿の残りを超えない
//   countedWithinListed  残りから引く入場の数が、名簿の残りを超えない
//   decisionWithEntry    別の人だったという決定は、窓口係が記録した入場と一緒に残る
//   holderNeverRefused   使っていない1回がある持ち主を、空きがあるのに断らない
//   entriesKept          先の入場の記録が、消えず、変わらない
//   neverNextWhileIn     その券で入った人が中にいる間に、窓口係が決めないまま、次の一人を入れない
//   withinCapacity       人が倒れる危険のあるエリアで、中にいる人数が、売ると決めた人数を超えない
module other_first {
  // 券は二枚。A は、写しが出回った持ち主の券。B は、ほかの持ち主の、1回の券。
  pure val TICKETS: Set[str] = Set("A", "B")
  pure val CAP: int = 2           // 人が倒れる危険のあるエリアで、売ると決めた人数。A と B で売り切れている
  type Entry = { ticket: str, who: str }   // who は、入場時の顔写真に写った人。"holder"（その券の持ち主）か "other"（A の写しを持つ別の人）

  var listed: str -> int     // 名簿の残りの回数
  var crowded: bool          // 混雑で人が倒れる危険のあるエリアか
  var log: List[Entry]       // 入場の記録。並びが通し番号
  var gone: Set[int]         // その後に、退場の記録がある入場の番号
  var decided: Set[int]      // 別の人だったと窓口係が決めた入場の番号
  var holderIn: str -> bool  // 持ち主が、本当に中にいるか
  var othersIn: int          // 別の人が、本当に中にいる人数
  var staffEntries: int      // 窓口係が記録した入場の数
  var refused: bool          // 使っていない1回がある持ち主を、空きがあるのに断ったことがある
  var nextWhileIn: bool      // 券で入った人が中にいる間に、窓口係が決めないまま、次の一人を入れたことがある
  var was: List[Entry]       // 一つ前の、入場の記録

  def ofTicket(t: str): Set[int] = log.indices().filter(i => log[i].ticket == t)
  def last(s: Set[int]): int = s.fold(-1, (m, i) => if (i > m) i else m)
  def isOther(i: int): bool = log[i].who == "other"
  // この入口での残り。別の人だったと決めた入場は、数えない。
  def leftWith(t: str, d: Set[int]): int = listed.get(t) - ofTicket(t).size() + ofTicket(t).intersect(d).size()
  // いま中にいるか。別の人だったと決めた入場は、持ち主の入場として見ない。
  def insideWith(t: str, d: Set[int]): bool = {
    val i = last(ofTicket(t).exclude(d))
    i >= 0 and not(i.in(gone))
  }
  // 最後の入場で入った人か。端末が、目の前の人の顔を、その入場の顔写真と照らす。
  def isLast(t: str, who: str): bool = ofTicket(t) != Set() and log[last(ofTicket(t))].who == who
  // これから同時に中にいうる人数。中にいるか、まだ入れる持ち主と、別の人だったと決めた入場のうち、退場の記録が無いもの。
  def mayBeInside(d: Set[int]): int = TICKETS.filter(t => insideWith(t, d) or leftWith(t, d) > 0).size() + d.exclude(gone).size()
  def bodies: int = TICKETS.filter(t => holderIn.get(t)).size() + othersIn
  def hasRoom(d: Set[int]): bool = not(crowded) or mayBeInside(d) <= CAP

  action init = {
    nondet a = Set(1, 2).oneOf()
    nondet c = Set(true, false).oneOf()
    initWith(a, c)
  }
  action initWith(a: int, c: bool): bool = all {
    listed' = Map("A" -> a, "B" -> 1), crowded' = c, log' = List(), gone' = Set(), decided' = Set(), holderIn' = TICKETS.mapBy(_ => false), othersIn' = 0, staffEntries' = 0,
    refused' = false, nextWhileIn' = false, was' = List(),
  }
  action keep = all { listed' = listed, crowded' = crowded, was' = log }

  // 別の人が、A の写しを見せる。端末が、登録写真と一致すると取り違える。残りがあり、記録で外にいれば入る。
  action otherEnters = all {
    log.indices().filter(i => isOther(i)).size() < 2, leftWith("A", decided) > 0, not(insideWith("A", decided)),
    log' = log.append({ ticket: "A", who: "other" }), othersIn' = othersIn + 1, nextWhileIn' = (nextWhileIn or holderIn.get("A")),
    gone' = gone, decided' = decided, holderIn' = holderIn, staffEntries' = staffEntries, refused' = refused, keep,
  }
  // 持ち主が入口に立つ。入れなければ、最後の入場で入ったのが本人なら係が退場を補い、別の人なら窓口係が決めて入れる。
  action holderComes(t: str): bool = {
    val left = leftWith(t, decided) > 0
    val direct = left and not(insideWith(t, decided))
    val help = not(direct) and left and isLast(t, "holder")
    val others = ofTicket(t).filter(i => isOther(i) and not(i.in(decided)))
    val all_ = decided.union(others)
    // 残りは、別の人の入場を除いて数え直す。その上で、本人の退場の記録が落ちていれば、窓口係が補う。
    val deskHelp = insideWith(t, all_) and isLast(t, "holder")
    val desk = not(direct) and not(help) and others != Set() and leftWith(t, all_) > 0 and (not(insideWith(t, all_)) or deskHelp) and hasRoom(all_)
    val ok = direct or help or desk
    val recorded = log.append({ ticket: t, who: "holder" })
    all {
      not(holderIn.get(t)),
      if (ok) all {
        log' = recorded,
        gone' = if (help or desk and deskHelp) gone.union(Set(last(ofTicket(t)))) else gone,
        decided' = if (desk) all_ else decided,
        holderIn' = holderIn.set(t, true), staffEntries' = if (desk) staffEntries + 1 else staffEntries,
        refused' = refused,
      } else all {
        log' = log, gone' = gone, decided' = decided, holderIn' = holderIn, staffEntries' = staffEntries,
        // 使っていない1回があるのに断った。空きを確かめられずに断るのは、決まりどおりである。
        refused' = (refused or (ofTicket(t).filter(i => not(isOther(i))).size() < listed.get(t) and hasRoom(all_))),
      },
      othersIn' = othersIn, nextWhileIn' = (nextWhileIn or (help and othersIn > 0 and not(isLast(t, "holder")))), keep,
    }
  }
  // 出ることは止めない。退場は、2回以上の権利で、最後の入場で入った人が出た時だけ記録し、落ちることもある。
  action holderLeaves(t: str, kept: bool): bool = all {
    holderIn.get(t), kept implies listed.get(t) >= 2 and (isLast(t, "holder")), holderIn' = holderIn.set(t, false), gone' = if (kept) gone.union(Set(last(ofTicket(t)))) else gone,
    log' = log, decided' = decided, othersIn' = othersIn, staffEntries' = staffEntries, refused' = refused, nextWhileIn' = nextWhileIn, keep,
  }
  action otherLeaves(kept: bool): bool = all {
    othersIn > 0, kept implies listed.get("A") >= 2 and (isLast("A", "other")), othersIn' = othersIn - 1, gone' = if (kept) gone.union(Set(last(ofTicket("A")))) else gone,
    log' = log, decided' = decided, holderIn' = holderIn, staffEntries' = staffEntries, refused' = refused, nextWhileIn' = nextWhileIn, keep,
  }
  action step = {
    nondet t = TICKETS.oneOf()
    nondet kept = Set(true, false).oneOf()
    any { otherEnters, holderComes(t), holderLeaves(t, kept), otherLeaves(kept) }
  }

  val holderWithinListed = TICKETS.forall(t => ofTicket(t).filter(i => not(isOther(i))).size() <= listed.get(t))
  val countedWithinListed = TICKETS.forall(t => ofTicket(t).exclude(decided).size() <= listed.get(t))
  val decisionWithEntry = decided != Set() implies staffEntries > 0
  val holderNeverRefused = not(refused)
  val entriesKept = length(log) >= length(was) and was.indices().forall(i => log[i] == was[i])
  val neverNextWhileIn = not(nextWhileIn)
  val withinCapacity = crowded implies bodies <= CAP

  // 場面に届いた例
  // BDD-GATE-ADMISSION-028：別の人が入った後、窓口係が決め、持ち主が入る。中には二人いる。
  run otherThenHolderTest =
    initWith(1, false).then(otherEnters).expect(leftWith("A", decided) == 0).then(holderComes("A")).expect(holderIn.get("A") and length(log) == 2 and decided == Set(0) and leftWith("A", decided) == 0 and othersIn == 1)
  run usedUpTest =
    initWith(1, false).then(holderComes("A")).then(holderLeaves("A", false)).then(holderComes("A")).expect(not(holderIn.get("A")) and length(log) == 1 and not(refused))
  // 残りがあっても、最後の入場が別の人なら、退場を補わず、窓口係が決めて入れる。
  run otherLastTest =
    initWith(2, false).then(otherEnters).expect(leftWith("A", decided) == 1).then(holderComes("A")).expect(holderIn.get("A") and decided == Set(0) and leftWith("A", decided) == 1)
  // 持ち主が中にいる間に、別の人が写しを見せて出ても、持ち主の退場にはならない。
  run otherLeavesTest =
    initWith(2, false).then(otherEnters).then(holderComes("A")).then(otherLeaves(true)).fail()
  // 別の人が先に入って出た後、持ち主が入って出て、退場の記録が落ちた。窓口係が、先の入場を決め、退場も補って入れる。
  run decideAndHelpTest =
    initWith(2, false).then(otherEnters).then(otherLeaves(true)).then(holderComes("A")).then(holderLeaves("A", false)).expect(leftWith("A", decided) == 0 and insideWith("A", decided))
      .then(holderComes("A")).expect(holderIn.get("A") and decided == Set(0) and gone == Set(0, 1) and leftWith("A", decided) == 0)
  // 人が倒れる危険のあるエリアが売り切れていれば、別の人が中にいるうちは入れない。
  run fullTest = initWith(1, true).then(otherEnters).then(holderComes("A")).expect(not(holderIn.get("A")) and length(log) == 1 and not(refused))
  // 別の人が出た記録があれば、売り切れていても入れる。
  run otherGoneTest = initWith(2, true).then(otherEnters).then(otherLeaves(true)).then(holderComes("A")).then(holderLeaves("A", false)).then(holderComes("A")).expect(holderIn.get("A") and bodies == 1 and decided == Set(0))
}
