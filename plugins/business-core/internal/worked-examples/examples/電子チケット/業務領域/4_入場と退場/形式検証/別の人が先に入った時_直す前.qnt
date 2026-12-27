// 別の人が先に入った時.qnt の決まりを、一つずつ変える。plan が、変えた決まりの名前である。変えない plan は asAgreed で、今の決まりと同じに動く。
// 性質の意味は、別の人が先に入った時.qnt と同じである。どの plan でどの性質が落ちるかは、検証の記録.md にある。
module other_first_before {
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
  var twice: int             // 同じ入場を、二度除いた数
  var plan: str              // 変えた決まり

  def ofTicket(t: str): Set[int] = log.indices().filter(i => log[i].ticket == t)
  def last(s: Set[int]): int = s.fold(-1, (m, i) => if (i > m) i else m)
  def isOther(i: int): bool = log[i].who == "other"
  // この入口での残り。別の人だったと決めた入場は、数えない。
  def leftWith(t: str, d: Set[int]): int = if (plan == "skipsCount" and t == "A" and d != Set()) 1 else listed.get(t) - ofTicket(t).size() + (if (plan == "countsAll" or plan == "deletesEntry") 0 else ofTicket(t).intersect(d).size()) + (if (t == "A") twice else 0)
  // いま中にいるか。別の人だったと決めた入場は、持ち主の入場として見ない。
  def insideWith(t: str, d: Set[int]): bool = {
    val i = last((if (plan == "decidedStillInside") ofTicket(t) else ofTicket(t).exclude(d)))
    i >= 0 and not(i.in(gone))
  }
  // 最後の入場で入った人か。端末が、目の前の人の顔を、その入場の顔写真と照らす。
  def isLast(t: str, who: str): bool = ofTicket(t) != Set() and log[last(ofTicket(t))].who == who
  // これから同時に中にいうる人数。中にいるか、まだ入れる持ち主と、別の人だったと決めた入場のうち、退場の記録が無いもの。
  def mayBeInside(d: Set[int]): int = TICKETS.filter(t => insideWith(t, d) or leftWith(t, d) > 0).size() + d.exclude(gone).size()
  def bodies: int = TICKETS.filter(t => holderIn.get(t)).size() + othersIn
  def hasRoom(d: Set[int]): bool = not(crowded) or (if (plan == "noRoomCheck") true else if (plan == "countInsideOnly") bodies < CAP else mayBeInside(d) <= CAP)

  action init = {
    nondet a = Set(1, 2).oneOf()
    nondet c = Set(true, false).oneOf()
    nondet p = PLANS.oneOf()
    initWith(a, c, p)
  }
  action initWith(a: int, c: bool, p: str): bool = all {
    listed' = Map("A" -> a, "B" -> 1), crowded' = c, log' = List(), gone' = Set(), decided' = Set(), holderIn' = TICKETS.mapBy(_ => false), othersIn' = 0, staffEntries' = 0,
    refused' = false, nextWhileIn' = false, was' = List(), twice' = 0, plan' = p,
  }
  action keep = all { listed' = listed, crowded' = crowded, was' = log, plan' = plan }

  // 別の人が、A の写しを見せる。端末が、登録写真と一致すると取り違える。残りがあり、記録で外にいれば入る。
  action otherEnters = all {
    log.indices().filter(i => isOther(i)).size() < 2, leftWith("A", decided) > 0, not(insideWith("A", decided)),
    log' = log.append({ ticket: "A", who: "other" }), othersIn' = othersIn + 1, nextWhileIn' = (nextWhileIn or holderIn.get("A")),
    gone' = gone, decided' = decided, holderIn' = holderIn, staffEntries' = staffEntries, refused' = refused, keep, twice' = twice,
  }
  // 持ち主が入口に立つ。入れなければ、最後の入場で入ったのが本人なら係が退場を補い、別の人なら窓口係が決めて入れる。
  action holderComes(t: str): bool = {
    val left = leftWith(t, decided) > 0
    val direct = left and not(insideWith(t, decided))
    val help = not(direct) and left and (plan == "helpByRegisteredPhoto" or isLast(t, "holder"))
    val others = ofTicket(t).filter(i => (plan == "misjudge" or isOther(i)) and not(i.in(decided)))
    val all_ = decided.union(others)
    // 残りは、別の人の入場を除いて数え直す。その上で、本人の退場の記録が落ちていれば、窓口係が補う。
    val deskHelp = insideWith(t, all_) and isLast(t, "holder") and plan != "deskNoHelp"
    val desk = not(direct) and not(help) and others != Set() and leftWith(t, all_) > 0 and (not(insideWith(t, all_)) or deskHelp) and hasRoom(all_)
    val ok = direct or help or desk
    val recorded = log.append({ ticket: t, who: "holder" })
    all {
      not(holderIn.get(t)),
      if (ok) all {
        log' = if (desk and plan == "decisionOnly") log else if (desk and plan == "deletesEntry") recorded.indices().fold(List(), (l, k) => if (k.in(others)) l else l.append(recorded[k])) else if (desk and plan == "changesEntry") recorded.indices().fold(List(), (l, k) => l.append(if (k.in(others)) { ticket: t, who: "holder" } else recorded[k])) else recorded,
        gone' = if (help or desk and deskHelp) gone.union(Set(last(ofTicket(t)))) else gone,
        decided' = if (desk and plan != "entryOnly" and plan != "deletesEntry") all_ else decided,
        holderIn' = (if (desk and plan == "decisionOnly") holderIn else holderIn.set(t, true)), staffEntries' = if (desk and plan != "decisionOnly") staffEntries + 1 else staffEntries,
        twice' = if (desk and plan == "decideTwice") twice + 1 else twice,
        refused' = refused,
      } else all {
        log' = log, gone' = gone, decided' = decided, holderIn' = holderIn, staffEntries' = staffEntries, twice' = twice,
        // 使っていない1回があるのに断った。空きを確かめられずに断るのは、決まりどおりである。
        refused' = (refused or (ofTicket(t).filter(i => not(isOther(i))).size() < listed.get(t) and hasRoom(all_))),
      },
      othersIn' = othersIn, nextWhileIn' = (nextWhileIn or (help and othersIn > 0 and not(isLast(t, "holder")))), keep,
    }
  }
  // 出ることは止めない。退場は、2回以上の権利で、最後の入場で入った人が出た時だけ記録し、落ちることもある。
  action holderLeaves(t: str, kept: bool): bool = all {
    holderIn.get(t), kept implies listed.get(t) >= 2 and (isLast(t, "holder") or plan == "exitOfAnyone"), holderIn' = holderIn.set(t, false), gone' = if (kept) gone.union(Set(last(ofTicket(t)))) else gone,
    log' = log, decided' = decided, othersIn' = othersIn, staffEntries' = staffEntries, refused' = refused, nextWhileIn' = nextWhileIn, keep, twice' = twice,
  }
  action otherLeaves(kept: bool): bool = all {
    othersIn > 0, kept implies listed.get("A") >= 2 and (plan == "exitOfAnyone" or isLast("A", "other")), othersIn' = othersIn - 1, gone' = if (kept) gone.union(Set(last(ofTicket("A")))) else gone,
    log' = log, decided' = decided, holderIn' = holderIn, staffEntries' = staffEntries, refused' = refused, nextWhileIn' = nextWhileIn, keep, twice' = twice,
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

  // 変えた決まり。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "countsAll", "skipsCount", "decidedStillInside", "deletesEntry", "changesEntry", "decideTwice", "decisionOnly", "entryOnly", "deskNoHelp", "misjudge", "helpByRegisteredPhoto", "exitOfAnyone", "countInsideOnly", "noRoomCheck")
  action stepAsAgreed = all { plan == "asAgreed", step }                             // 決まりを変えない。どの性質も通る
  action stepCountsAll = all { plan == "countsAll", step }                           // 別の人だったと決めた入場も、残りから引く
  action stepSkipsCount = all { plan == "skipsCount", step }                         // 一度決めたら、残りを確かめない
  action stepDecidedStillInside = all { plan == "decidedStillInside", step }         // 別の人だったと決めた入場を、持ち主が中にいることに数える
  action stepDeletesEntry = all { plan == "deletesEntry", step }                     // 別の人だったと決めた入場を消す
  action stepChangesEntry = all { plan == "changesEntry", step }                     // 別の人だったと決めた入場を、持ち主の入場に書き換える
  action stepDecideTwice = all { plan == "decideTwice", step }                       // 同じ入場を、二度除く
  action stepDecisionOnly = all { plan == "decisionOnly", step }                     // 決定だけが残り、新しい入場が残らない
  action stepEntryOnly = all { plan == "entryOnly", step }                           // 新しい入場だけが残り、決定が残らない
  action stepDeskNoHelp = all { plan == "deskNoHelp", step }                         // 残りを数え直した後に、本人の落ちた退場を補わない
  action stepMisjudge = all { plan == "misjudge", step }                             // 窓口係が、持ち主の入場を、別の人のものと見誤る
  action stepHelpByRegisteredPhoto = all { plan == "helpByRegisteredPhoto", step }   // 登録写真だけを照らし、最後の入場で入った人かを見ずに、退場を補う
  action stepExitOfAnyone = all { plan == "exitOfAnyone", step }                     // 券を見せれば、だれが出ても、持ち主の退場として記録する
  action stepCountInsideOnly = all { plan == "countInsideOnly", step }               // いま中にいる人数だけを見て、これから入る人の分を空けない
  action stepNoRoomCheck = all { plan == "noRoomCheck", step }                       // 中の空きを確かめない
}
