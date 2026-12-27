// 二つの入口の記録が、どの順に届いても数え方が一つに決まり、示せない一回分を持ち主に請求しないか（直した後）。
// 確かめる決まりと、性質の名前（どれも入場の精算の業務知識）：
//   状態不変条件1「使い終えた回数は、発行した回数以下である」               usedWithinIssued
//   状態不変条件2「数え方の決まった入場は、どれも無くならない」             nothingLost
//   遷移制約（持ち主が負うから移るのは、異議で主催者が負うへだけ）          decidedStays
//   「出来事の順序」                                                         sameWhateverOrder
//   「持ち主が負うと決める」「異議を受ける」                                 neverChargeUnproven
//   「回数を超えた入場の疑い」                                               neverDoubtWithin
//   「有効期間」                                                             evidenceKept
//   「将来の義務」                                                           settles
// 届くことと締めることの重なりは「記録の到着と締めの重なり.qnt」、だれが負うかの決定の重なりは「だれが負うかの決定の重なり.qnt」で調べる。
// ここでは、どの処理も一歩で確定する。
//
// 捨てたもの：来場者の名、認証手段、代金。権利は一つで、発行した回数は1回か2回、入場の記録は3件である。
// 端末が記した時刻は、本当の順と合わないことがあるので、3件の並びを6通りすべて初めに選ぶ。
// 本当に起きたこと（self＝持ち主がもう一度入った、gave＝渡した券で別の人が入った、copied＝複製した券で別の人が入った）も初めに選ぶ。判定する人は、届いた記録からしか知れない。
// 入場時の顔写真が見分けられることもあれば、見分けられないこともある。見分けられない写しでは、別の人が持ち主に見えることもある。
// 判定する人は、本当に起きたこと（truth）を見ない。見るのは、写しが見分けられるか、別の人に見えるか、渡したと示せるかだけである。
// 記録は、締めた後も、異議を受け終えた後も届く。
//
//   安全性 usedWithinIssued   使い終えた回数が、発行した回数を超えない
//          sameWhateverOrder  締めた時に使い終えたとした記録は、届いた順を使わずに求めた答えと同じである
//          neverChargeUnproven 券を複製された人に、請求しない
//          neverDoubtWithin   発行した回数に収まる入場を、調べない
//   保存   nothingLost        締めた記録はどれも残り、数え方のどれか一つに入っている
//          evidenceKept       異議を受ける間と、受けた異議に答えるまでは、入場時の顔写真が残っている
//   遷移   decidedStays       使い終えた記録と、主催者が負うと決めた記録は、次の一歩でもそのままである
//   収束   settles            どの記録も、使い終えたか、だれが負うかが決まる
//
//   quint verify "記録と数え方.qnt" --backend=tlc --invariants usedWithinIssued sameWhateverOrder neverChargeUnproven neverDoubtWithin nothingLost evidenceKept → 違反なし
//   quint verify "記録と数え方.qnt" --backend=tlc --temporal decidedStays → 違反なし
//   quint verify "記録と数え方.qnt" --backend=tlc --temporal settles → 違反なし
//   quint verify "記録と数え方.qnt" --backend=tlc --temporal settlesByClosingOnly → 違反。残った入場をいつか片付けるという前提を外すと、調べている入場が残り続ける
//   quint test "記録と数え方.qnt"                                    → 前件に届く例
module settlement {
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
  action receive(e: int): bool = all {
    keepWorld,
    records' = records.union(Set(e)), erased' = erased,
    if (closed == "no" or records.contains(e)) keepCount
    else all {
      used' = if (used.size() < issued) used.union(Set(e)) else used,
      organizer' = if (used.size() < issued) organizer else organizer.union(Set(e)),
      closed' = closed, checking' = checking, holder' = holder, appealsOpen' = appealsOpen, waiting' = waiting,
    },
  }
  action closeWith(how: str): bool = all {
    closed == "no", closed' = how,
    used' = earliest(records, clock, issued), checking' = records.exclude(earliest(records, clock, issued)),
    organizer' = organizer, holder' = holder, appealsOpen' = appealsOpen, waiting' = waiting, keepWorld, keepRecords,
  }
  action closeDay = all { records == ENTRIES, closeWith("complete") }
  action closeAtDeadline = closeWith("deadline")

  // 持ち主が負うと決めるのは、記録がそろい、本人が入ったと写しで示せるか、渡したと示せるときだけである。
  action decideHolder(e: int): bool = all {
    closed == "complete", checking.contains(e), (facesClear and not(looksOther)) or handedShown,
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
  action endAppeals = all {
    closed != "no", checking == Set(), appealsOpen, appealsOpen' = false, waiting' = waiting,
    closed' = closed, used' = used, checking' = checking, organizer' = organizer, holder' = holder, keepWorld, keepRecords,
  }
  // 入場時の顔写真を消すのは、異議を受け終え、受けた異議に答えた後だけである。入場の記録は消さない。
  // 権利は一つなので、三件の写しは、どれも同じ異議の証拠である。
  action erase = all { not(appealsOpen), waiting == Set(), not(erased), erased' = true, records' = records, keepWorld, keepCount }
  action stutter = all { keepWorld, keepRecords, keepCount }

  action closeAny = any { closeDay, closeAtDeadline }
  action putAwayAny = all { checking != Set(), nondet e = checking.oneOf() putAway(e) }
  action step = {
    nondet e = ENTRIES.oneOf()
    nondet ok = Set(true, false).oneOf()
    any { receive(e), closeAny, decideHolder(e), putAwayAny, appeal(e), answerAppeal(e, ok), endAppeals, erase, stutter }
  }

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

  // 遷移制約。持ち主が負うから移る先は、主催者が負うだけである。
  temporal decidedStays = always(orKeep(
    used.subseteq(next(used)) and organizer.subseteq(next(organizer)) and holder.subseteq(next(holder).union(next(organizer))), (used, organizer, holder)))

  // 収束。前提は二つである。期限にはいつか締める。調べている一件は、期限に主催者が引き受ける。
  temporal daysAreClosed = weakFair(closeAny, closed)
  temporal excessIsPutAway = weakFair(putAwayAny, (checking, organizer))
  // 片付けることを前提から外した形。調べている入場が残りうる。
  temporal settlesByClosingOnly = daysAreClosed implies eventually(always(closed != "no" and checking == Set()))
  temporal settles = (daysAreClosed and excessIsPutAway) implies eventually(always(closed != "no" and checking == Set()))

  // 前件に届く例
  pure val INORDER: int -> int = Map(1 -> 1, 2 -> 2, 3 -> 3)
  // 端末の時刻が逆でも、届く順が違っても、同じ記録を使い終えたとする。
  run orderDoesNotMatterTest =
    initWith(1, Map(1 -> 3, 2 -> 2, 3 -> 1), "copied", true, true, false).then(receive(2)).then(receive(3)).then(receive(1)).then(closeDay)
      .expect(used == Set(3) and checking == Set(1, 2) and records == ENTRIES)
  run threeArrive(n: int, t: str, f: bool, l: bool, h: bool): bool =
    initWith(n, INORDER, t, f, l, h).then(receive(1)).then(receive(2)).then(receive(3))
  // 持ち主がもう一度入ったと写しで示せれば、持ち主が負う。使い終えた回数は変わらない。
  run holderAgainTest =
    threeArrive(2, "self", true, false, false).then(closeDay).then(decideHolder(3)).expect(holder == Set(3) and used == Set(1, 2))
  // BDD-ADMISSION-SETTLEMENT-005：渡したと示せれば、持ち主が負う。
  run handedTest =
    threeArrive(2, "gave", true, true, true).then(closeDay).then(decideHolder(3)).expect(holder == Set(3) and used == Set(1, 2))
  // 複製した券で別の人が入ったなら、請求できず、主催者が負う。
  run copiedTest =
    threeArrive(2, "copied", true, true, false).then(closeDay).expect(checking == Set(3)).then(putAway(3)).expect(organizer == Set(3) and holder == Set())
  run copiedNotChargedTest = threeArrive(2, "copied", true, true, false).then(closeDay).then(decideHolder(3)).fail()
  // 見分けられない写しで、持ち主に見えても、請求できない。
  run blurredFacesTest =
    threeArrive(1, "copied", false, false, false).then(closeDay).expect(checking == Set(2, 3)).then(decideHolder(2)).fail()
  // 記録がそろわずに期限が来たら、請求せずに片付ける。
  run deadlineTest =
    initWith(1, INORDER, "gave", true, true, true).then(receive(1)).then(receive(2)).then(closeAtDeadline).then(putAway(2)).then(receive(3))
      .expect(organizer == Set(2, 3) and holder == Set())
  // 発行した回数に収まる二件は、そろわずに締めても、どちらも調べない。
  run withinIssuedTest =
    initWith(2, INORDER, "gave", true, true, true).then(receive(1)).then(receive(2)).then(closeAtDeadline).expect(used == Set(1, 2) and checking == Set())
  // 異議を受け終えた後に、入場時の顔写真を消す。入場の記録と数え方は残る。
  run eraseAfterAppealsTest =
    threeArrive(2, "gave", true, true, true).then(closeDay).then(decideHolder(3))
      .then(appeal(3)).then(answerAppeal(3, true)).expect(not(erased) and holder == Set() and organizer == Set(3)).then(endAppeals).then(erase)
      .expect(erased and records == ENTRIES and used == Set(1, 2))
  // BDD-ADMISSION-SETTLEMENT-027：期限の前に受けた異議には、期限の後に答える。答えるまで消せず、答えた後に消す。
  run answerAfterDeadlineTest =
    threeArrive(2, "gave", true, true, true).then(closeDay).then(decideHolder(3))
      .then(appeal(3)).then(endAppeals).expect(waiting == Set(3) and not(erased)).then(answerAppeal(3, false)).then(erase)
      .expect(erased and holder == Set(3) and records == ENTRIES)
  run eraseBeforeAnswerTest =
    threeArrive(2, "gave", true, true, true).then(closeDay).then(decideHolder(3)).then(appeal(3)).then(endAppeals).then(erase).fail()
  // 異議を受けている間は、消せない。
  run keepWhileAppealsTest = initWith(1, INORDER, "gave", true, true, true).then(receive(1)).then(closeAtDeadline).then(erase).fail()
}
