// 外の予定との重なりの知らせと、承認が行き違う。
// 確かめる決まり：時間を押さえて手放すまでの業務連携の「外の予定との重なりを伝える」と「許さない状態の組み合わせ」の四つめ。
//
// 承認が要る部屋では、承認か同意を受け付ける時に一度だけ重なりを見て、代金を待つ間に重なっても成立させる。すぐ成立する部屋では、成立する時まで見る。
// 捨てたもの：ほかの申込み、返事の期限の時刻。
// 予約の約束は、外の予定を直接は知らず、届いた知らせだけを読む。知らせは、遅れ、入れ替わり、もう一度届く。
//
//   安全性 neverKnowinglyDouble 重なりを知った後で、承認を受け付けないか、すぐ成立する部屋の申込みを成立させない
//   一致   overlapIsKnown       いちばん後の知らせが届いていれば、いまの重なりを正しく知っている
//   約束   promiseStays         外の予定が届いただけでは、承認した申込みも、成立した予約も消えない
//   収束   everyoneLearns       成立する前の申込みは終わり、重なりは貸す人に伝わる
//
//   quint verify "外の予定と承認の行き違い.qnt" --backend=tlc --invariants neverKnowinglyDouble overlapIsKnown promiseStays
//   quint verify "外の予定と承認の行き違い.qnt" --backend=tlc --temporal everyoneLearns
//   quint verify "外の予定と承認の行き違い.qnt" --backend=tlc --temporal learnsWithoutArrival
//   quint verify "外の予定と承認の行き違い.qnt" --backend=tlc --temporal learnsWithoutDeadline
//   quint verify "外の予定と承認の行き違い.qnt" --backend=tlc --temporal neverOverlapped
//   quint test "外の予定と承認の行き違い.qnt"
module outside_plan {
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
  action step = any { planChanges, receiveAny, agree, paid, refuse, hostCancels, same }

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

  // 前件に届く例
  // 10月8日：成立した後に、城戸の予定が届く。予約は残り、日下部が取り消す。
  run foundAfterAgreedTest =
    start(false).then(agree).then(planChanges).expect(status == "agreed" and not(known)).then(receive((1, true)))
      .expect(status == "agreed" and known).then(hostCancels).expect(status == "hostCancelled")
  // 成立する前に重なりを知れば、成立させない。
  run foundBeforeAgreedTest = start(false).then(planChanges).then(receive((1, true))).then(agree).fail()
  // 外の予定が消えたと知れば、成立させてよい。
  run planGoneTest = start(false).then(planChanges).then(receive((1, true))).then(planChanges).then(receive((2, false))).then(agree).expect(status == "agreed" and not(knewWhenAgreed))
  // 承認と行き違う。成立した後に、重なりを知る。
  run crossedTest = start(false).then(planChanges).then(agree).then(receive((1, true))).expect(status == "agreed" and known and not(knewWhenAgreed))
  // 承認を受け付けた後、代金を待つ間に、重なりを知る。受け取れれば成立する。
  run foundWhilePayingTest = start(true).then(agree).then(planChanges).then(receive((1, true))).expect(status == "paying" and known).then(paid).expect(status == "agreed" and not(knewWhenAgreed))
  // 二度目の知らせが先に、一度目の知らせが後に届く。
  run swappedTest = start(true).then(planChanges).then(planChanges).then(receive((2, false))).then(receive((1, true))).expect(not(known))
}
