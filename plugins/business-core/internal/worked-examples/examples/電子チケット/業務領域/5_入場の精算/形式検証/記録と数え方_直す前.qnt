// 二つの入口の記録が、どの順に届いても数え方が一つに決まり、不正でない人が不正と決められないか（直す前）。
// 状態、数、捨てたもの、性質と決まりの対応は「記録と数え方.qnt」と同じである。残し方と決め方だけが違う十の案を並べる。
// 案5から案10は、条件を一つだけ外した形である。
//
//   quint verify "記録と数え方_直す前.qnt" --backend=tlc --step=stepFirstArrived --invariants sameWhateverOrder
//     → 違反。先に届いたほうを使い終えたとすると、届く順で答えが変わる。
//   quint verify "記録と数え方_直す前.qnt" --backend=tlc --step=stepResultOnly --invariants nothingLost
//     → 違反。数え方の結果だけを残し、超えた記録を捨てると、二度の入場があったことが消える。
//   quint verify "記録と数え方_直す前.qnt" --backend=tlc --step=stepResultOnly --invariants usedWithinIssued
//     → 違反なし。使い終えた回数だけを見ていると、捨てた記録に気づけない。
//   quint verify "記録と数え方_直す前.qnt" --backend=tlc --step=stepRecordsOnly --invariants usedWithinIssued
//     → 違反。届いた入場をどれも使い終えたと読むと、発行した回数を超える。
//   quint verify "記録と数え方_直す前.qnt" --backend=tlc --step=stepAccuseByCount --invariants neverAccuseSame
//     → 違反。回数を超えたことだけで決めると、もう一度入っただけの人を不正とする。
//   quint verify "記録と数え方_直す前.qnt" --backend=tlc --step=stepTrustBlurred --invariants neverAccuseSame
//     → 違反。写しが見分けられるかだけを確かめないと、見誤って、もう一度入っただけの人を不正とする。
//   quint verify "記録と数え方_直す前.qnt" --backend=tlc --step=stepLateIgnoresRoom --invariants usedWithinIssued
//     → 違反。締めた後の記録で、残りだけを確かめないと、発行した回数を超える。
//   quint verify "記録と数え方_直す前.qnt" --backend=tlc --step=stepCloseMissing --invariants sameWhateverOrder
//     → 違反。そろったかだけを確かめずに締めると、足りない記録のまま数え、そろった時の答えと違う。
//   quint verify "記録と数え方_直す前.qnt" --backend=tlc --step=stepDoubtSecond --invariants neverDoubtWithin
//     → 違反。発行した回数だけを見ないと、回数に収まる二度目の入場を調べる。
//   quint verify "記録と数え方_直す前.qnt" --backend=tlc --step=stepEraseEarly --invariants evidenceKept
//     → 違反。異議を受け終えたかだけを確かめずに消すと、異議を受ける間に入場時の顔写真が無くなる。
//   quint verify "記録と数え方_直す前.qnt" --backend=tlc --step=stepEraseAtDeadline --invariants evidenceKept
//     → 違反。受けた異議に答えたかだけを確かめずに消すと、期限の間際に申し出た人に答える前に、入場時の顔写真が無くなる。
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
  var looksOther: bool         // 写しと持ち主の話から、別の人が入ったと見える
  // 残した記録
  var records: Set[int]
  var erased: bool             // 入場時の顔写真を消した
  // 数え方
  var closed: str              // "no"、"complete"、"deadline"
  var used: Set[int]
  var checking: Set[int]
  var notCounted: Set[int]
  var fraud: Set[int]          // 数えないと決めたうち、不正
  var appealsOpen: bool        // 異議を受け付けている
  var waiting: Set[int]        // 異議を受けて、まだ答えを返していない入場

  action init = {
    nondet n = Set(1, 2).oneOf()
    nondet c = CLOCKS.oneOf()
    nondet t = Set("same", "other").oneOf()
    nondet f = Set(true, false).oneOf()
    nondet l = Set(true, false).oneOf()
    // 見分けられる写しなら、見えるとおりが本当のことである。
    all { f implies l == (t == "other"), initWith(n, c, t, f, l) }
  }
  action initWith(n: int, c: int -> int, t: str, f: bool, l: bool): bool = all {
    looksOther' = l,
    issued' = n, clock' = c, truth' = t, facesClear' = f, records' = Set(), erased' = false,
    closed' = "no", used' = Set(), checking' = Set(), notCounted' = Set(), fraud' = Set(), appealsOpen' = true, waiting' = Set(),
  }
  action keepWorld = all { issued' = issued, clock' = clock, truth' = truth, facesClear' = facesClear, looksOther' = looksOther }
  action keepCount = all { closed' = closed, used' = used, checking' = checking, notCounted' = notCounted, fraud' = fraud, appealsOpen' = appealsOpen, waiting' = waiting }
  action keepRecords = all { records' = records, erased' = erased }

  // 届いた記録は、番号が同じなら一件である。締めるまで、数え方を決めない。
  // 期限に締めた後に見つかった記録は、残りがあれば使い終え、無ければ数えない。
  action receive(plan: str, e: int): bool = all {
    keepWorld,
    records' = records.union(Set(e)), erased' = erased,
    if (plan == "firstArrived" and closed == "no" and not(records.contains(e)) and used.size() < issued) all {
      used' = used.union(Set(e)), closed' = closed, checking' = checking, notCounted' = notCounted, fraud' = fraud, appealsOpen' = appealsOpen, waiting' = waiting,
    }
    else if (closed == "no" or records.contains(e)) keepCount
    else all {
      used' = if (used.size() < issued or plan == "lateIgnoresRoom") used.union(Set(e)) else used,
      notCounted' = if (used.size() < issued or plan == "lateIgnoresRoom") notCounted else notCounted.union(Set(e)),
      closed' = closed, checking' = checking, fraud' = fraud, appealsOpen' = appealsOpen, waiting' = waiting,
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
      notCounted' = notCounted, fraud' = fraud, appealsOpen' = appealsOpen, waiting' = waiting, keepWorld,
    }
  }
  action closeDay(plan: str): bool = all { records == ENTRIES or plan == "closeMissing", closeWith(plan, "complete") }
  action closeAtDeadline(plan: str): bool = closeWith(plan, "deadline")

  // 不正と決めるのは、記録がそろい、別の人だと写しで示せるときだけである。
  action decideFraud(plan: str, e: int): bool = all {
    closed == "complete", checking.contains(e), plan != "accuseByCount" implies looksOther and (facesClear or plan == "trustBlurred"),
    checking' = checking.exclude(Set(e)), notCounted' = notCounted.union(Set(e)), fraud' = fraud.union(Set(e)),
    closed' = closed, used' = used, appealsOpen' = appealsOpen, waiting' = waiting, keepWorld, keepRecords,
  }
  action putAway(e: int): bool = all {
    checking.contains(e), checking' = checking.exclude(Set(e)), notCounted' = notCounted.union(Set(e)),
    closed' = closed, used' = used, fraud' = fraud, appealsOpen' = appealsOpen, waiting' = waiting, keepWorld, keepRecords,
  }
  // 異議を受けるのは、期限までである。答えは、期限の後にも返す。
  action appeal(e: int): bool = all {
    appealsOpen, fraud.contains(e), waiting' = waiting.union(Set(e)),
    closed' = closed, used' = used, checking' = checking, notCounted' = notCounted, fraud' = fraud, appealsOpen' = appealsOpen, keepWorld, keepRecords,
  }
  // 入場時の顔写真を見直して答える。異議が通れば、理由だけが変わる。
  action answerAppeal(e: int, accepted: bool): bool = all {
    waiting.contains(e), not(erased), waiting' = waiting.exclude(Set(e)), fraud' = if (accepted) fraud.exclude(Set(e)) else fraud,
    closed' = closed, used' = used, checking' = checking, notCounted' = notCounted, appealsOpen' = appealsOpen, keepWorld, keepRecords,
  }
  action endAppeals = all {
    closed != "no", checking == Set(), appealsOpen, appealsOpen' = false, waiting' = waiting,
    closed' = closed, used' = used, checking' = checking, notCounted' = notCounted, fraud' = fraud, keepWorld, keepRecords,
  }
  // 入場時の顔写真を消すのは、異議を受け終えた後だけである。入場の記録は消さない。
  action erase(plan: str): bool = all { not(appealsOpen) or plan == "eraseEarly", waiting == Set() or plan == "eraseAtDeadline", not(erased), erased' = true, records' = records, keepWorld, keepCount }
  action stutter = all { keepWorld, keepRecords, keepCount }

  action actions(plan: str): bool = {
    nondet e = ENTRIES.oneOf()
    nondet ok = Set(true, false).oneOf()
    any { receive(plan, e), closeDay(plan), closeAtDeadline(plan), decideFraud(plan, e), putAway(e), appeal(e), answerAppeal(e, ok), endAppeals, erase(plan), stutter }
  }
  action step = stepFirstArrived
  // 案1：届いた時に、残りがあれば使い終えたとする。
  action stepFirstArrived = actions("firstArrived")
  // 案2：締めた時に、使い終えた記録だけを残す。
  action stepResultOnly = actions("resultOnly")
  // 案3：残っている記録を、そのまま使った回数と読む。
  action stepRecordsOnly = actions("recordsOnly")
  // 案4：回数を超えた入場を、写しを見ずに不正と決める。
  action stepAccuseByCount = actions("accuseByCount")
  // 案5：見分けられない写しでも、別の人に見えれば不正と決める。
  action stepTrustBlurred = actions("trustBlurred")
  // 案6：締めた後に見つかった記録を、残りを見ずに使い終えたとする。
  action stepLateIgnoresRoom = actions("lateIgnoresRoom")
  // 案7：記録がそろったかを確かめずに、そろったとして締める。
  action stepCloseMissing = actions("closeMissing")
  // 案8：発行した回数を見ず、二度目の入場をすべて調べる。
  action stepDoubtSecond = actions("doubtSecond")
  // 案9：異議を受け終えたかを確かめずに、入場時の顔写真を消す。
  action stepEraseEarly = actions("eraseEarly")
  // 案10：受けた異議に答えたかを確かめずに、期限が過ぎたら入場時の顔写真を消す。
  action stepEraseAtDeadline = actions("eraseAtDeadline")

  val usedWithinIssued = used.size() <= issued
  // 右の答えは、届いた順をどこにも使わない。
  val sameWhateverOrder = closed == "complete" implies used == earliest(ENTRIES, clock, issued)
  val neverAccuseSame = truth == "same" implies fraud == Set()
  val neverDoubtWithin = checking != Set() implies used.size() == issued
  val nothingLost = and {
    used.intersect(checking) == Set(), used.intersect(notCounted) == Set(), checking.intersect(notCounted) == Set(),
    closed == "complete" implies used.union(checking).union(notCounted) == ENTRIES,
    closed != "no" implies used.union(checking).union(notCounted) == records,
  }
  val evidenceKept = (appealsOpen or waiting != Set()) implies not(erased)
}
