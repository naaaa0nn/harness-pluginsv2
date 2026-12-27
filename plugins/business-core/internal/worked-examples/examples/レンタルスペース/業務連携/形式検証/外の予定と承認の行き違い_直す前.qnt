// 外の予定との重なりの知らせと、承認が行き違うとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「外の予定と承認の行き違い.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module outside_plan_before {
  type Notice = (int, bool)   // 何度目の知らせかと、重なっているか
  pure val LAST = 3           // 外の予定が変わる回数。探索のための上限で、業務の上限ではない

  // 貸し出せる時間の側
  var overlap: bool           // 外の予定が、この申込みの時間と重なっているか
  var turn: int
  var sent: Set[Notice]
  // 予約の約束の側
  var consents: bool          // 承認が要る部屋
  var status: str             // waiting 返事か代金を待つ、paying 承認を受け付けて代金を待つ、agreed 成立、refused 不成立、hostCancelled 貸す人が取り消した
  var known: bool             // 重なっていると知っているか
  var seen: int               // いちばん後に使った知らせ
  // 検査のためだけに持つ
  var knewWhenAgreed: bool    // 承認を受け付けた時か、すぐ成立する部屋で成立した時に、重なりを知っていた
  var droppedByItself: bool

  action init = { nondet c = Set(true, false).oneOf() start(c) }
  action start(c: bool): bool = all {
    consents' = c,
    overlap' = false, turn' = 0, sent' = Set(), status' = "waiting", known' = false, seen' = 0,
    knewWhenAgreed' = false, droppedByItself' = false,
  }
  action keepSpace = all { consents' = consents, overlap' = overlap, turn' = turn, sent' = sent }
  action keepGhost = all { knewWhenAgreed' = knewWhenAgreed, droppedByItself' = droppedByItself }
  action same = all { keepSpace, keepGhost, status' = status, known' = known, seen' = seen }

  // 外の予定が届くか、消えるたびに、重なりが変わったと知らせる。
  action planChanges = all {
    consents' = consents, turn < LAST, overlap' = not(overlap), turn' = turn + 1, sent' = sent.union(Set((turn + 1, not(overlap)))),
    keepGhost, status' = status, known' = known, seen' = seen,
  }

  // 予約の約束の側。いちばん後の知らせだけを使う。
  action receive(m: Notice): bool = all {
    sent.contains(m), keepSpace, keepGhost, status' = status,
    known' = if (m._1 > seen) m._2 else known, seen' = if (m._1 > seen) m._1 else seen,
  }
  action receiveNewest = all { turn > seen, nondet m = sent.oneOf() all { m._1 == turn, receive(m) } }

  // 期限切れ、取り下げ、貸す人が断る、代金を受け取れない。
  action refuse = all { status == "waiting" or status == "paying", status' = "refused", keepSpace, keepGhost, known' = known, seen' = seen }
  // 成立した予約と外の予定が重なっていると知り、貸す人が予約の方を断る。
  action hostCancels = all { status == "agreed", known, status' = "hostCancelled", keepSpace, keepGhost, known' = known, seen' = seen }
  // 重なりを知っている間は、承認を受け付けず、すぐ成立する部屋では成立させない。
  action agree = all {
    status == "waiting", not(known), status' = if (consents) "paying" else "agreed", knewWhenAgreed' = known,
    droppedByItself' = droppedByItself, keepSpace, known' = known, seen' = seen,
  }
  // 承認した申込みは、代金を受け取れれば、重なりを知った後でも成立する。
  action paid = all { status == "paying", status' = "agreed", keepSpace, keepGhost, known' = known, seen' = seen }
  action receiveAny = all { sent != Set(), nondet m = sent.oneOf() receive(m) }
  action step = stepAsAgreed
  action stepAsAgreed = any { planChanges, receiveAny, agree, paid, refuse, hostCancels, same }

  val neverKnowinglyDouble = not(knewWhenAgreed)
  // いちばん後の知らせが届いていれば、いま重なっているかを正しく知っている。
  val overlapIsKnown = seen == turn implies known == overlap
  // 承認した申込みが終わるのは代金を受け取れない時だけで、成立した予約が終わるのは貸す人が選んだときだけである。
  val promiseStays = not(droppedByItself)

  // 収束。前提は、最後の知らせがいつか届くことと、成立する前の申込みがいつか終わることの二つである。
  val learned = status != "waiting" and status != "paying" and seen == turn and known == overlap
  temporal arrives = weakFair(receiveNewest, seen)
  temporal waitingEnds = weakFair(refuse, status)
  temporal everyoneLearns = (arrives and waitingEnds) implies eventually(always(learned))
  temporal learnsWithoutArrival = waitingEnds implies eventually(always(learned))
  temporal learnsWithoutDeadline = arrives implies eventually(always(learned))
  temporal neverOverlapped = (arrives and waitingEnds) implies always(not(status == "agreed" and overlap))

  // 何度目かを見ずに、届いた順に使う。
  action receiveAsArrived = all {
    sent != Set(), nondet m = sent.oneOf()
    all { keepSpace, keepGhost, status' = status, known' = m._2, seen' = if (m._1 > seen) m._1 else seen },
  }
  action stepArrivalOrder = any { planChanges, receiveAsArrived, agree, paid, refuse, hostCancels, same }
  // 重なりを知っていても、承認を受け付けるか、成立させる。
  action agreeAnyway = all {
    status == "waiting", status' = if (consents) "paying" else "agreed", knewWhenAgreed' = known, droppedByItself' = droppedByItself, keepSpace, known' = known, seen' = seen,
  }
  action stepAgreeAnyway = any { planChanges, receiveAny, agreeAnyway, paid, refuse, hostCancels, same }
  // 外の予定が届いたら、成立した予約を消す。
  action drop(s: str): bool = all {
    status == s, known, status' = "refused", droppedByItself' = true, knewWhenAgreed' = knewWhenAgreed, keepSpace, known' = known, seen' = seen,
  }
  action stepDropPromise = any { planChanges, receiveAny, agree, paid, refuse, drop("agreed"), same }
  // 代金を待つ間に重なったら、承認した申込みを終わらせる。
  action stepDropConsented = any { planChanges, receiveAny, agree, paid, refuse, hostCancels, drop("paying"), same }
  // 重なりが無くなったことは伝えない。
  action planChangesHalf = all {
    consents' = consents, turn < LAST, overlap' = not(overlap), turn' = turn + 1, sent' = if (overlap) sent.union(Set((turn + 1, true))) else sent.union(Set((turn + 1, not(overlap)))),
    keepGhost, status' = status, known' = known, seen' = seen,
  }
  action stepNoEndNotice = any { planChangesHalf, receiveAny, agree, paid, refuse, hostCancels, same }
}
