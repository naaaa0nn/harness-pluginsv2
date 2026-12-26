// 振込が戻るか、結果が分からなくなっても、同じ支払明細の額を二度払わず、払えないまま止まることも無いか（直した後）。
// 確かめる決まりと、性質の名前：
//   貸す人への精算の業務知識 状態不変条件4「一枚の支払明細で、戻っていない振込は高々一件である」  oneLive、paidAtMostOnce
//   貸す人への精算の業務知識「振込を頼む」のきっかけと拒否条件                                  neverStuck、waitingEnds
//   貸す人への精算の業務知識 遷移制約「結果を待っているから、もう一度結果を待っているには移らない」 oneLive
//   貸す人への精算の永続化 BDD-HOST-PAYOUT-022「頼み直しが重なっても、振込は一件だけ増える」     oneLive、paidAtMostOnce
//   貸す人への精算の永続化 BDD-HOST-PAYOUT-024「1回目が戻ったという知らせが二度届いても、2回目の振込は変わらない」                   paidAtMostOnce
//
//   paidAtMostOnce  口座に残っている入金は、高々一件である
//   oneLive         戻ったとも、受け付けられなかったとも分かっていない振込は、高々一件である
//   waitingEnds     結果を待つ状態は、いつか終わる
//   neverStuck      お金が渡っておらず、結果を待つ振込も無く、いまの口座が正しければ、頼める
//
// 依頼は、読む一歩と確定する一歩に分けた。銀行の側で起きることと、運営がそれを知ることも分けた。
// 銀行に頼んだつもりの振込は、届かないこともある。知らせは何度でも届く。振込は3回まで、口座の届け直しは1回である。
// 捨てたもの：金額、日付、営業日。支払明細は一枚で、額はどの振込でも同じである。
//
//   quint verify "振込の戻りと頼み直し.qnt" --backend=tlc --invariants paidAtMostOnce oneLive neverStuck → 違反なし
//   quint verify "振込の戻りと頼み直し.qnt" --backend=tlc --temporal=waitingEnds → 違反なし
//   quint test "振込の戻りと頼み直し.qnt" → 普通に進む例と、違反が起こりうる場面の例
module transfer_retry {
  // bank：銀行の側の本当の状態。known：運営が知っている結果。account：頼んだ時の口座が、届け直しの前(0)か後(1)か。
  type Attempt = { bank: str, known: str, account: int, fixedWhenReturned: bool }
  type Request = { busy: bool, allowed: bool }
  pure val WORKERS: Set[int] = Set(1, 2)
  pure val LIMIT: int = 3
  pure val IDLE: Request = { busy: false, allowed: false }

  var attempts: List[Attempt]
  var goodAccount: int          // 正しい口座。0なら最初の届けが正しく、1なら届け直した後が正しい
  var account: int              // いまの届け
  var requests: int -> Request  // 読み終えて、まだ確定していない依頼

  // 戻ったか、受け付けられなかったと分かっていない振込
  def live(a: Attempt): bool = a.known == "waiting" or a.known == "paid"
  val lives = attempts.indices().filter(i => live(attempts[i]))
  // 頼んでよいか。戻った後は、その振込に使った口座が、いまの届けと違うときだけ頼み直す。
  // 受け付けられなかった振込は、口座が同じでも頼み直す。
  def mayRequest(fixedAfterReturn: bool, retryUnknown: bool): bool = {
    if (attempts.length() == 0) true
    else {
      val last = attempts[attempts.length() - 1]
      or {
        and { lives.size() == 0, last.known == "rejected" },
        and { lives.size() == 0, last.known == "returned",
              if (fixedAfterReturn) account == 1 and not(last.fixedWhenReturned) else last.account != account },
        and { retryUnknown, last.known == "waiting" },
      }
    }
  }

  action init = all {
    attempts' = List(), account' = 0, requests' = WORKERS.mapBy(w => IDLE),
    nondet g = Set(0, 1).oneOf() goodAccount' = g,
  }
  action setup(g: int): bool = all { attempts' = List(), account' = 0, requests' = WORKERS.mapBy(w => IDLE), goodAccount' = g }

  action read(w: int, fixedAfterReturn: bool, retryUnknown: bool): bool = all {
    not(requests.get(w).busy), attempts.length() < LIMIT,
    requests' = requests.set(w, { busy: true, allowed: mayRequest(fixedAfterReturn, retryUnknown) }),
    attempts' = attempts, goodAccount' = goodAccount, account' = account,
  }
  // 先に振込を記録し、その後で銀行に頼む。銀行に届いたかどうかは、この時は分からない。
  action commit(w: int, reaches: bool, asRead: bool, fixedAfterReturn: bool, retryUnknown: bool): bool = all {
    requests.get(w).busy, requests' = requests.set(w, IDLE), goodAccount' = goodAccount, account' = account,
    val ok = if (asRead) requests.get(w).allowed else mayRequest(fixedAfterReturn, retryUnknown)
    attempts' = if (ok and attempts.length() < LIMIT)
        attempts.append({ bank: if (reaches) "accepted" else "lost", known: "waiting", account: account, fixedWhenReturned: false })
      else attempts,
  }
  // 銀行の側で、口座に入るか、戻る。
  action settle(i: int): bool = all {
    attempts.indices().contains(i), attempts[i].bank == "accepted",
    attempts' = attempts.replaceAt(i, attempts[i].with("bank", if (attempts[i].account == goodAccount) "landed" else "returned")),
    goodAccount' = goodAccount, account' = account, requests' = requests,
  }
  // 振込 i の結果の知らせが届き、振込 target の結果として記録する。同じ知らせは何度でも届く。
  action learn(i: int, target: int, tellRejected: bool): bool = all {
    attempts.indices().contains(i), attempts.indices().contains(target),
    attempts[i].bank != "lost" or tellRejected,
    // 銀行が、口座に入る前に「入金された」と知らせ、後から「戻った」と改めることもある。
    val told = if (attempts[i].bank == "landed" or attempts[i].bank == "accepted") "paid" else if (attempts[i].bank == "returned") "returned" else "rejected"
    attempts' = if (attempts[target].known == "returned" or attempts[target].known == "rejected") attempts
      else attempts.replaceAt(target, attempts[target].with("known", told).with("fixedWhenReturned", account == 1)),
    goodAccount' = goodAccount, account' = account, requests' = requests,
  }
  // 貸す人が、口座を届け直す。戻ったと知らされる前に、自分で気づくこともある。
  action fixAccount = all {
    goodAccount == 1, account == 0, account' = 1, attempts' = attempts, goodAccount' = goodAccount, requests' = requests,
  }
  action stutter = all { attempts' = attempts, goodAccount' = goodAccount, account' = account, requests' = requests }

  action steps(asRead: bool, fixedAfterReturn: bool, retryUnknown: bool, toLast: bool, tellRejected: bool): bool = {
    nondet w = WORKERS.oneOf()
    nondet i = 0.to(LIMIT - 1).oneOf()
    nondet reaches = Set(true, false).oneOf()
    any {
      read(w, fixedAfterReturn, retryUnknown), commit(w, reaches, asRead, fixedAfterReturn, retryUnknown),
      settle(i), learn(i, if (toLast) attempts.length() - 1 else i, tellRejected), fixAccount, stutter,
    }
  }
  action step = steps(false, false, false, false, true)

  val paidAtMostOnce = attempts.indices().filter(i => attempts[i].bank == "landed").size() <= 1
  val oneLive = lives.size() <= 1
  // 最初の振込の結果を待つ状態は、銀行に確かめ続ければ、いつか終わる（活性）。知らせの一歩だけに弱い公平性を置く。
  action learnFirst = learn(0, 0, true)
  val firstWaiting = attempts.length() > 0 and attempts[0].known == "waiting"
  temporal waitingEnds = weakFair(learnFirst, (attempts, goodAccount, account, requests)) implies always(firstWaiting implies eventually(not(firstWaiting)))
  val neverStuck = (lives.size() == 0 and account == goodAccount) implies mayRequest(false, false)

  action ask(w: int, reaches: bool): bool = read(w, false, false).then(commit(w, reaches, false, false, false))
  // 一回で入金される。
  run paidTest = setup(0).then(ask(1, true)).then(settle(0)).then(learn(0, 0, true)).expect(attempts[0].known == "paid" and lives.size() == 1)
  // 口座が違って戻り、直してから頼み直して入金される（BDD-HOST-PAYOUT-015）。
  run returnedAndRetriedTest =
    setup(1).then(ask(1, true)).then(settle(0)).then(learn(0, 0, true)).then(fixAccount).then(ask(1, true)).then(settle(1)).then(learn(1, 1, true))
      .expect(attempts[0].known == "returned" and attempts[1].known == "paid")
  // 結果が分からない間の、二度目の依頼は、振込を増やさない（BDD-HOST-PAYOUT-016、BDD-HOST-PAYOUT-023）。
  run unknownIsNotRetriedTest = setup(0).then(ask(1, true)).then(ask(2, true)).expect(attempts.length() == 1)
  // 二つの頼み直しが、どちらも「頼んでよい」と読む（BDD-HOST-PAYOUT-022）。
  run bothReadTest =
    setup(1).then(ask(1, true)).then(settle(0)).then(learn(0, 0, true)).then(fixAccount).then(read(1, false, false)).then(read(2, false, false))
      .expect(requests.get(1).allowed and requests.get(2).allowed)
      .then(commit(1, true, false, false, false)).then(commit(2, true, false, false, false)).expect(attempts.length() == 2)
  // 1回目が戻ったという知らせが、2回目を頼んだ後にもう一度届く（BDD-HOST-PAYOUT-024）。
  run returnToldTwiceTest =
    setup(1).then(ask(1, true)).then(settle(0)).then(learn(0, 0, true)).then(fixAccount).then(ask(1, true)).then(learn(0, 0, true))
      .expect(attempts[1].known == "waiting")
  // 戻ったと分かる前に口座を直していても、頼み直せる（BDD-HOST-PAYOUT-027）。
  run fixedBeforeToldTest =
    setup(1).then(ask(1, true)).then(fixAccount).then(settle(0)).then(learn(0, 0, true)).then(ask(1, true)).expect(attempts.length() == 2)
  // 入金されたと聞いた後で、戻ったと知らされ、口座を直して頼み直す。
  run paidThenReturnedTest =
    setup(1).then(ask(1, true)).then(learn(0, 0, true)).expect(attempts[0].known == "paid").then(settle(0)).then(learn(0, 0, true))
      .expect(attempts[0].known == "returned").then(fixAccount).then(ask(1, true)).expect(attempts.length() == 2)
  // 銀行が受け付けていなかったと分かり、同じ口座で頼み直す（BDD-HOST-PAYOUT-026）。
  run rejectedAndRetriedTest =
    setup(0).then(ask(1, false)).then(learn(0, 0, true)).then(ask(1, true)).then(settle(1)).then(learn(1, 1, true)).expect(attempts[1].known == "paid")
}
