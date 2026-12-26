// 外の予定との重なりの知らせと、承認が行き違う（直す前）。
// 確かめる決まり：時間を押さえて手放すまでの業務連携の「外の予定との重なりを伝える」と「許さない状態の組み合わせ」の四つめ。
// 捨てたものは「外の予定と承認の行き違い.qnt」と同じである。違うのは、下の三つの形だけである。
//
//   既定の step        知らせを、届いた順に使う
//   stepAgreeAnyway    重なりを知っていても、成立させる
//   stepDropPromise    外の予定が届いたら、成立した予約を消す
//
//   quint verify "外の予定と承認の行き違い_直す前.qnt" --backend=tlc --invariants overlapIsKnown → 違反。古い知らせが、新しい知らせを消す
//   quint verify "外の予定と承認の行き違い_直す前.qnt" --backend=tlc --step=stepAgreeAnyway --invariants neverKnowinglyDouble → 違反
//   quint verify "外の予定と承認の行き違い_直す前.qnt" --backend=tlc --step=stepDropPromise --invariants promiseStays → 違反
module outside_plan {
  type Notice = (int, bool)   // 何度目の知らせかと、重なっているか
  pure val LAST = 3           // 外の予定が変わる回数。探索のための上限で、業務の上限ではない

  // 貸し出せる時間の側
  var overlap: bool           // 外の予定が、この申込みの時間と重なっているか
  var turn: int
  var sent: Set[Notice]
  // 予約の約束の側
  var status: str             // waiting 成立する前、agreed 成立、refused 不成立、hostCancelled 貸す人が取り消した
  var known: bool             // 重なっていると知っているか
  var seen: int               // いちばん後に使った知らせ
  // 検査のためだけに持つ
  var knewWhenAgreed: bool
  var droppedByItself: bool

  action init = all {
    overlap' = false, turn' = 0, sent' = Set(), status' = "waiting", known' = false, seen' = 0,
    knewWhenAgreed' = false, droppedByItself' = false,
  }
  action keepSpace = all { overlap' = overlap, turn' = turn, sent' = sent }
  action keepGhost = all { knewWhenAgreed' = knewWhenAgreed, droppedByItself' = droppedByItself }
  action same = all { keepSpace, keepGhost, status' = status, known' = known, seen' = seen }

  // 外の予定が届くか、消えるたびに、重なりが変わったと知らせる。
  action planChanges = all {
    turn < LAST, overlap' = not(overlap), turn' = turn + 1, sent' = sent.union(Set((turn + 1, not(overlap)))),
    keepGhost, status' = status, known' = known, seen' = seen,
  }

  // 予約の約束の側。何度目かを見ずに、届いた順に使う。
  action receive(m: Notice): bool = all {
    sent.contains(m), keepSpace, keepGhost, status' = status, known' = m._2, seen' = if (m._1 > seen) m._1 else seen,
  }
  action receiveNewestOnly(m: Notice): bool = all { m._1 > seen, receive(m) }

  // 期限切れ、取り下げ、貸す人が断る、代金を受け取れない。
  action refuse = all { status == "waiting", status' = "refused", keepSpace, keepGhost, known' = known, seen' = seen }
  // 成立した予約と外の予定が重なっていると知り、貸す人が予約の方を断る。
  action hostCancels = all { status == "agreed", known, status' = "hostCancelled", keepSpace, keepGhost, known' = known, seen' = seen }
  // 重なりを知っている間は、成立させない。
  action agree = all {
    status == "waiting", not(known), status' = "agreed", knewWhenAgreed' = known,
    droppedByItself' = droppedByItself, keepSpace, known' = known, seen' = seen,
  }
  action receiveAny = all { sent != Set(), nondet m = sent.oneOf() receive(m) }
  action receiveNew = all { sent != Set(), nondet m = sent.oneOf() receiveNewestOnly(m) }
  action step = any { planChanges, receiveAny, agree, refuse, hostCancels, same }
  action agreeAnyway = all {
    status == "waiting", status' = "agreed", knewWhenAgreed' = known,
    droppedByItself' = droppedByItself, keepSpace, known' = known, seen' = seen,
  }
  action stepAgreeAnyway = any { planChanges, receiveNew, agreeAnyway, refuse, hostCancels, same }
  action dropPromise = all {
    status == "agreed", known, status' = "refused", droppedByItself' = true, knewWhenAgreed' = knewWhenAgreed,
    keepSpace, known' = known, seen' = seen,
  }
  action stepDropPromise = any { planChanges, receiveNew, agree, refuse, dropPromise, same }

  val neverKnowinglyDouble = not(knewWhenAgreed)
  // いちばん後の知らせが届いていれば、いま重なっているかを正しく知っている。
  val overlapIsKnown = seen == turn implies known == overlap
  // 成立した予約が終わるのは、貸す人が選んだときだけである。
  val promiseStays = not(droppedByItself)
}
