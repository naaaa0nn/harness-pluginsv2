// 記録と数え方.qnt の決まりを、一つずつ変える。plan が、変えた決まりの名前である。asAgreed は、今の決まりと同じに動く。
// 状態、数、性質の意味は、記録と数え方.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module settlement_before {
  pure val ENTRIES: Set[int] = Set(1, 2, 3)
  pure val CLOCKS: Set[int -> int] = ENTRIES.setOfMaps(ENTRIES).filter(c => tuples(ENTRIES, ENTRIES).forall(p => p._1 == p._2 or c.get(p._1) != c.get(p._2)))
  // 時刻の早い順に n 件。
  pure def earliest(s: Set[int], c: int -> int, n: int): Set[int] = s.filter(e => s.filter(x => c.get(x) < c.get(e)).size() < n)

  // 起きたこと。途中で変わらない。
  var issued: int
  var clock: int -> int
  var truth: str
  var facesClear: bool
  var looksOther: bool         // 写しでは、別の人が入ったと見える
  var handedShown: bool        // 持ち主が券を渡したと示せる
  // 残した記録
  var records: Set[int]
  var erased: bool             // 入場時の顔写真を消した
  // 数え方
  var closed: str              // "no"、"complete"、"deadline"
  var used: Set[int]
  var checking: Set[int]
  var organizer: Set[int]      // 主催者が負うと決めた
  var holder: Set[int]         // 持ち主が負うと決めた
  var appealsOpen: bool        // 異議を受け付けている
  var waiting: Set[int]        // 異議を受けて、まだ答えを返していない入場

  action init = {
    nondet n = Set(1, 2).oneOf()
    nondet c = CLOCKS.oneOf()
    nondet t = Set("self", "gave", "copied").oneOf()
    nondet f = Set(true, false).oneOf()
    nondet l = Set(true, false).oneOf()
    nondet h = Set(true, false).oneOf()
    // 見分けられる写しなら、見えるとおりが本当のことである。渡したと示せるのは、本当に渡したときだけである。
    all { f implies l == (t != "self"), h implies t == "gave", initWith(n, c, t, f, l, h) }
  }
  action initWith(n: int, c: int -> int, t: str, f: bool, l: bool, h: bool): bool = all {
    looksOther' = l, handedShown' = h,
    issued' = n, clock' = c, truth' = t, facesClear' = f, records' = Set(), erased' = false,
    closed' = "no", used' = Set(), checking' = Set(), organizer' = Set(), holder' = Set(), appealsOpen' = true, waiting' = Set(),
  }
  action keepWorld = all { issued' = issued, clock' = clock, truth' = truth, facesClear' = facesClear, looksOther' = looksOther, handedShown' = handedShown }
  action keepCount = all { closed' = closed, used' = used, checking' = checking, organizer' = organizer, holder' = holder, appealsOpen' = appealsOpen, waiting' = waiting }
  action keepRecords = all { records' = records, erased' = erased }

  // 届いた記録は、番号が同じなら一件である。締めるまで、数え方を決めない。
  // 期限に締めた後に見つかった記録は、残りがあれば使い終え、無ければ主催者が負う。
  action receive(plan: str, e: int): bool = all {
    keepWorld,
    records' = records.union(Set(e)), erased' = erased,
    if (plan == "firstArrived" and closed == "no" and not(records.contains(e)) and used.size() < issued) all {
      used' = used.union(Set(e)), closed' = closed, checking' = checking, organizer' = organizer, holder' = holder, appealsOpen' = appealsOpen, waiting' = waiting,
    }
    else if (closed == "no" or records.contains(e)) keepCount
    else all {
      used' = if (used.size() < issued or plan == "lateIgnoresRoom") used.union(Set(e)) else used,
      organizer' = if (used.size() < issued or plan == "lateIgnoresRoom") organizer else organizer.union(Set(e)),
      closed' = closed, checking' = checking, holder' = holder, appealsOpen' = appealsOpen, waiting' = waiting,
    },
  }
  action closeWith(plan: str, how: str): bool = {
    val counted =
      if (plan == "firstArrived") used
      else if (plan == "recordsOnly") records
      else if (plan == "doubtSecond") earliest(records, clock, 1)
      else earliest(records, clock, issued)
    all {
      closed == "no", closed' = how, used' = counted,
      checking' = if (plan == "resultOnly") Set() else records.exclude(counted),
      records' = if (plan == "resultOnly") counted else records, erased' = erased,
      organizer' = organizer, holder' = holder, appealsOpen' = appealsOpen, waiting' = waiting, keepWorld,
    }
  }
  action closeDay(plan: str): bool = all { records == ENTRIES or plan == "closeMissing", closeWith(plan, "complete") }
  action closeAtDeadline(plan: str): bool = closeWith(plan, "deadline")

  // 持ち主が負うと決めるのは、記録がそろい、本人が入ったと写しで示せるか、渡したと示せるときだけである。
  action decideHolder(plan: str, e: int): bool = all {
    closed == "complete" or plan == "holderIncomplete" and closed == "deadline", checking.contains(e), or {
      plan == "chargeByCount", handedShown, not(looksOther) and (facesClear or plan == "trustBlurred"), looksOther and plan == "handedUnchecked",
    },
    checking' = checking.exclude(Set(e)), organizer' = organizer, holder' = holder.union(Set(e)),
    closed' = closed, used' = used, appealsOpen' = appealsOpen, waiting' = waiting, keepWorld, keepRecords,
  }
  action putAway(e: int): bool = all {
    checking.contains(e), checking' = checking.exclude(Set(e)), organizer' = organizer.union(Set(e)),
    closed' = closed, used' = used, holder' = holder, appealsOpen' = appealsOpen, waiting' = waiting, keepWorld, keepRecords,
  }
  // 異議を受けるのは、期限までである。答えは、期限の後にも返す。
  action appeal(e: int): bool = all {
    appealsOpen, holder.contains(e), waiting' = waiting.union(Set(e)),
    closed' = closed, used' = used, checking' = checking, organizer' = organizer, holder' = holder, appealsOpen' = appealsOpen, keepWorld, keepRecords,
  }
  // 入場時の顔写真を見直して答える。異議が通れば、主催者が負う。
  action answerAppeal(e: int, accepted: bool): bool = all {
    waiting.contains(e), not(erased), waiting' = waiting.exclude(Set(e)), holder' = if (accepted) holder.exclude(Set(e)) else holder,
    organizer' = if (accepted) organizer.union(Set(e)) else organizer, closed' = closed, used' = used, checking' = checking, appealsOpen' = appealsOpen, keepWorld, keepRecords,
  }
  action endAppeals(plan: str): bool = all {
    closed != "no", checking == Set() or plan == "endAppealsEarly", appealsOpen, appealsOpen' = false, waiting' = waiting,
    closed' = closed, used' = used, checking' = checking, organizer' = organizer, holder' = holder, keepWorld, keepRecords,
  }
  // 入場時の顔写真を消すのは、異議を受け終えた後だけである。入場の記録は消さない。
  action erase(plan: str): bool = all { not(appealsOpen) or plan == "eraseEarly", waiting == Set() or plan == "eraseAtDeadline", not(erased), erased' = true, records' = records, keepWorld, keepCount }
  action stutter = all { keepWorld, keepRecords, keepCount }

  action actions(plan: str): bool = {
    nondet e = ENTRIES.oneOf()
    nondet ok = Set(true, false).oneOf()
    any { receive(plan, e), closeDay(plan), closeAtDeadline(plan), decideHolder(plan, e), putAway(e), appeal(e), answerAppeal(e, ok), endAppeals(plan), erase(plan), stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = actions("asAgreed")                            // 決まりを変えない。どの性質も通る
  action stepFirstArrived = actions("firstArrived")                    // 届いた時に、残りがあれば使い終えたとする
  action stepCloseMissing = actions("closeMissing")                    // 記録がそろったかを確かめずに、そろったとして締める
  action stepRecordsOnly = actions("recordsOnly")                      // 残っている記録を、すべて使い終えたとする
  action stepLateIgnoresRoom = actions("lateIgnoresRoom")              // 締めた後に見つかった記録を、残りを見ずに使い終えたとする
  action stepDoubtSecond = actions("doubtSecond")                      // 発行した回数を見ず、二度目の入場をすべて調べる
  action stepResultOnly = actions("resultOnly")                        // 締めた時に、使い終えた記録だけを残す
  action stepEraseEarly = actions("eraseEarly")                        // 異議を受け終えたかを確かめずに、入場時の顔写真を消す
  action stepEraseAtDeadline = actions("eraseAtDeadline")              // 受けた異議に答えたかを確かめずに、入場時の顔写真を消す
  action stepEndAppealsEarly = actions("endAppealsEarly")              // 調べている入場が残るうちに、異議を締め切る
  action stepChargeByCount = actions("chargeByCount")                  // 回数を超えたことだけで、持ち主が負うと決める
  action stepTrustBlurred = actions("trustBlurred")                    // 見分けられない写真でも、持ち主に見えれば、持ち主が負うと決める
  action stepHandedUnchecked = actions("handedUnchecked")              // 渡したと示せるかを確かめずに、持ち主が負うと決める
  action stepHolderIncomplete = actions("holderIncomplete")            // 記録がそろわずに締めた日でも、持ち主が負うと決める

  val usedWithinIssued = used.size() <= issued
  // 右の答えは、届いた順をどこにも使わない。
  val sameWhateverOrder = closed == "complete" implies used == earliest(ENTRIES, clock, issued)
  val neverChargeUnproven = truth == "copied" implies holder == Set()
  val neverDoubtWithin = checking != Set() implies used.size() == issued
  val nothingLost = and {
    used.intersect(checking) == Set(), used.union(checking).intersect(organizer) == Set(), used.union(checking).union(organizer).intersect(holder) == Set(),
    closed == "complete" implies used.union(checking).union(organizer).union(holder) == ENTRIES,
    closed != "no" implies used.union(checking).union(organizer).union(holder) == records,
  }
  val evidenceKept = (appealsOpen or waiting != Set()) implies not(erased)
}
