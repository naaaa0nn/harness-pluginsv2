// 二つの入口の記録が、どの順に届いても数え方が一つに決まり、不正でない人が不正と決められないか（直した後）。
// 確かめる決まり：入場の精算の業務知識「出来事の順序」「入口の記録を受ける」「その日を締める」「不正と決める」「超えた入場を片付ける」「異議を受ける」「有効期間」。
//
// 捨てたもの：来場者の名、入れ方、代金。権利は一つで、発行した回数は1回か2回、入場の記録は3件である。
// 端末が記した時刻は、本当の順と合わないことがあるので、3件の並びを6通りすべて初めに選ぶ。
// 本当に起きたこと（again＝同じ人が退場して戻った、other＝別の人を入れた）も初めに選ぶ。判定する人は、届いた記録からしか知れない。
// 顔の写しが見分けられることもあれば、見分けられないこともある。
//
//   安全性 usedWithinIssued   使い終えた回数が、発行した回数を超えない
//          sameWhateverOrder  締めた時に使い終えたとした記録は、届いた順を使わずに求めた答えと同じである
//          neverAccuseReturned 退場して戻った人が、不正と決められない
//   保存   nothingLost        締めた記録はどれも残り、数え方のどれか一つに入っている
//          evidenceKept       異議を受ける間は、顔の写しと退場の記録が残っている
//   収束   settles            どの記録も、使い終えたか、数えないと決めたになる
//
//   quint verify "記録と数え方.qnt" --backend=tlc --invariants usedWithinIssued sameWhateverOrder neverAccuseReturned nothingLost evidenceKept → 違反なし
//   quint verify "記録と数え方.qnt" --backend=tlc --temporal settles → 違反なし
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
  // 残した記録
  var records: Set[int]
  var exitArrived: bool
  var erased: bool             // 顔の写しと退場の記録を消した
  // 数え方
  var closed: str              // "no"、"complete"、"deadline"
  var used: Set[int]
  var checking: Set[int]
  var notCounted: Set[int]
  var fraud: Set[int]          // 数えないと決めたうち、不正
  var appealsOpen: bool

  action init = {
    nondet n = Set(1, 2).oneOf()
    nondet c = CLOCKS.oneOf()
    nondet t = Set("again", "other").oneOf()
    nondet f = Set(true, false).oneOf()
    initWith(n, c, t, f)
  }
  action initWith(n: int, c: int -> int, t: str, f: bool): bool = all {
    issued' = n, clock' = c, truth' = t, facesClear' = f, records' = Set(), exitArrived' = false, erased' = false,
    closed' = "no", used' = Set(), checking' = Set(), notCounted' = Set(), fraud' = Set(), appealsOpen' = true,
  }
  action keepWorld = all { issued' = issued, clock' = clock, truth' = truth, facesClear' = facesClear }
  action keepCount = all { closed' = closed, used' = used, checking' = checking, notCounted' = notCounted, fraud' = fraud, appealsOpen' = appealsOpen }
  action keepRecords = all { records' = records, exitArrived' = exitArrived, erased' = erased }

  // 届いた記録は、番号が同じなら一件である。締めるまで、数え方を決めない。
  // 期限に締めた後に見つかった記録は、残りがあれば使い終え、無ければ数えない。
  action receive(e: int): bool = all {
    closed != "complete", appealsOpen, keepWorld,
    records' = records.union(Set(e)), exitArrived' = exitArrived, erased' = erased,
    if (closed == "no" or records.contains(e)) keepCount
    else all {
      used' = if (used.size() < issued) used.union(Set(e)) else used,
      notCounted' = if (used.size() < issued) notCounted else notCounted.union(Set(e)),
      closed' = closed, checking' = checking, fraud' = fraud, appealsOpen' = appealsOpen,
    },
  }
  action receiveExit = all {
    truth == "again", closed != "complete", exitArrived' = true, records' = records, erased' = erased, keepWorld, keepCount,
  }
  val allArrived = records == ENTRIES and (truth == "again" implies exitArrived)
  action closeWith(how: str): bool = all {
    closed == "no", closed' = how,
    used' = earliest(records, clock, issued), checking' = records.exclude(earliest(records, clock, issued)),
    notCounted' = notCounted, fraud' = fraud, appealsOpen' = appealsOpen, keepWorld, keepRecords,
  }
  action closeDay = all { allArrived, closeWith("complete") }
  action closeAtDeadline = closeWith("deadline")

  // 不正と決めるのは、記録がそろい、退場が無く、別の人だと写しで示せるときだけである。
  action decideFraud(e: int): bool = all {
    closed == "complete", checking.contains(e), not(exitArrived), facesClear and truth == "other",
    checking' = checking.exclude(Set(e)), notCounted' = notCounted.union(Set(e)), fraud' = fraud.union(Set(e)),
    closed' = closed, used' = used, appealsOpen' = appealsOpen, keepWorld, keepRecords,
  }
  action putAway(e: int): bool = all {
    checking.contains(e), checking' = checking.exclude(Set(e)), notCounted' = notCounted.union(Set(e)),
    closed' = closed, used' = used, fraud' = fraud, appealsOpen' = appealsOpen, keepWorld, keepRecords,
  }
  // 異議が通れば、理由だけが変わる。
  action appeal(e: int): bool = all {
    appealsOpen, not(erased), fraud.contains(e), fraud' = fraud.exclude(Set(e)),
    closed' = closed, used' = used, checking' = checking, notCounted' = notCounted, appealsOpen' = appealsOpen, keepWorld, keepRecords,
  }
  action endAppeals = all {
    closed != "no", checking == Set(), appealsOpen, appealsOpen' = false,
    closed' = closed, used' = used, checking' = checking, notCounted' = notCounted, fraud' = fraud, keepWorld, keepRecords,
  }
  // 顔の写しと退場の記録を消すのは、異議を受け終えた後だけである。入場の記録は消さない。
  action erase = all { not(appealsOpen), not(erased), erased' = true, records' = records, exitArrived' = exitArrived, keepWorld, keepCount }
  action stutter = all { keepWorld, keepRecords, keepCount }

  action closeAny = any { closeDay, closeAtDeadline }
  action putAwayAny = all { checking != Set(), nondet e = checking.oneOf() putAway(e) }
  action step = {
    nondet e = ENTRIES.oneOf()
    any { receive(e), receiveExit, closeAny, decideFraud(e), putAwayAny, appeal(e), endAppeals, erase, stutter }
  }

  val usedWithinIssued = used.size() <= issued
  // 右の答えは、届いた順をどこにも使わない。
  val sameWhateverOrder = closed == "complete" implies used == earliest(ENTRIES, clock, issued)
  val neverAccuseReturned = truth == "again" implies fraud == Set()
  val nothingLost = and {
    used.intersect(checking) == Set(), used.intersect(notCounted) == Set(), checking.intersect(notCounted) == Set(),
    closed == "complete" implies used.union(checking).union(notCounted) == ENTRIES,
    closed != "no" implies used.union(checking).union(notCounted) == records,
  }
  val evidenceKept = appealsOpen implies not(erased)

  // 収束。前提は二つである。期限にはいつか締める。調べている一件は、期限に主催者が引き受ける。
  temporal daysAreClosed = weakFair(closeAny, closed)
  temporal excessIsPutAway = weakFair(putAwayAny, (checking, notCounted))
  temporal settles = (daysAreClosed and excessIsPutAway) implies eventually(always(closed != "no" and checking == Set()))

  // 前件に届く例
  pure val INORDER: int -> int = Map(1 -> 1, 2 -> 2, 3 -> 3)
  // 端末の時刻が逆でも、届く順が違っても、同じ記録を使い終えたとする。
  run orderDoesNotMatterTest =
    initWith(1, Map(1 -> 3, 2 -> 2, 3 -> 1), "other", true).then(receive(2)).then(receive(3)).then(receive(1)).then(closeDay)
      .expect(used == Set(3) and checking == Set(1, 2) and records == ENTRIES)
  // 退場の記録が届くまで締められず、届けば、不正とは決められない。
  run waitsForExitTest =
    initWith(2, INORDER, "again", true).then(receive(1)).then(receive(2)).then(receive(3)).expect(not(allArrived))
      .then(receiveExit).then(closeDay).expect(checking == Set(3)).then(decideFraud(3)).fail()
  // 別の人だと示せれば、不正と決まる。使い終えた回数は変わらない。
  run fraudTest =
    initWith(2, INORDER, "other", true).then(receive(1)).then(receive(2)).then(receive(3)).then(closeDay).then(decideFraud(3))
      .expect(fraud == Set(3) and used == Set(1, 2))
  // 記録がそろわずに期限が来たら、不正と決めずに片付ける。
  run deadlineTest =
    initWith(1, INORDER, "other", true).then(receive(1)).then(receive(2)).then(closeAtDeadline).then(putAway(2)).then(receive(3))
      .expect(notCounted == Set(2, 3) and fraud == Set())
}
