// 振込が戻るか、結果が分からなくなったとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「振込の戻りと頼み直し.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module transfer_retry_before {
  // bank：銀行の側の本当の状態。past：振込日の締め切りを過ぎた。known：運営が知っている結果。account：頼んだ時の口座が、届け直しの前(0)か後(1)か。
  type Attempt = { bank: str, past: bool, known: str, account: int, fixedWhenReturned: bool }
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
  // 先に振込を記録する。銀行に頼むのは、その後である。
  action commit(w: int, asRead: bool, fixedAfterReturn: bool, retryUnknown: bool): bool = all {
    requests.get(w).busy, requests' = requests.set(w, IDLE), goodAccount' = goodAccount, account' = account,
    val ok = if (asRead) requests.get(w).allowed else mayRequest(fixedAfterReturn, retryUnknown)
    attempts' = if (ok and attempts.length() < LIMIT)
        attempts.append({ bank: "unsent", past: false, known: "waiting", account: account, fixedWhenReturned: false })
      else attempts,
  }
  // 銀行に頼む。acceptsLate なら、締め切りを過ぎた頼みも受け付ける。
  action send(i: int, acceptsLate: bool): bool = all {
    attempts.indices().contains(i), attempts[i].bank == "unsent", acceptsLate or not(attempts[i].past),
    attempts' = attempts.replaceAt(i, attempts[i].with("bank", "accepted")), goodAccount' = goodAccount, account' = account, requests' = requests,
  }
  action deadline(i: int): bool = all {
    attempts.indices().contains(i), not(attempts[i].past),
    attempts' = attempts.replaceAt(i, attempts[i].with("past", true)), goodAccount' = goodAccount, account' = account, requests' = requests,
  }
  // 銀行の側で、口座に入るか、戻る。
  action settle(i: int): bool = all {
    attempts.indices().contains(i), attempts[i].bank == "accepted",
    attempts' = attempts.replaceAt(i, attempts[i].with("bank", if (attempts[i].account == goodAccount) "landed" else "returned")),
    goodAccount' = goodAccount, account' = account, requests' = requests,
  }
  // tellRejected なら、締め切りの後に尋ねて、受け付けていないと分かる。early なら、締め切りの前の答えも使う。
  // 振込 i の結果の知らせが届き、振込 target の結果として記録する。同じ知らせは何度でも届く。
  action learn(i: int, target: int, tellRejected: bool, early: bool): bool = all {
    attempts.indices().contains(i), attempts.indices().contains(target),
    attempts[i].bank != "unsent" or (tellRejected and (attempts[i].past or early)),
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

  action steps(asRead: bool, fixedAfterReturn: bool, retryUnknown: bool, toLast: bool, tellRejected: bool, early: bool, acceptsLate: bool): bool = {
    nondet w = WORKERS.oneOf()
    nondet i = 0.to(LIMIT - 1).oneOf()
    any {
      read(w, fixedAfterReturn, retryUnknown), commit(w, asRead, fixedAfterReturn, retryUnknown),
      send(i, acceptsLate), deadline(i), settle(i), learn(i, if (toLast) attempts.length() - 1 else i, tellRejected, early), fixAccount, stutter,
    }
  }
  action step = stepAsAgreed
  action stepAsAgreed = steps(false, false, false, false, true, false, false)

  val paidAtMostOnce = attempts.indices().filter(i => attempts[i].bank == "landed").size() <= 1
  val oneLive = lives.size() <= 1
  // 最初の振込の結果を待つ状態は、銀行に確かめ続ければ、いつか終わる（活性）。締め切りが過ぎることと、結果を尋ねることだけは、いつか起きるとする。
  action learnFirst = learn(0, 0, true, false)
  action deadlineFirst = deadline(0)
  val firstWaiting = attempts.length() > 0 and attempts[0].known == "waiting"
  temporal waitingEnds = (weakFair(learnFirst, attempts) and weakFair(deadlineFirst, attempts)) implies always(firstWaiting implies eventually(not(firstWaiting)))
  val neverStuck = (lives.size() == 0 and account == goodAccount) implies mayRequest(false, false)

  // 頼んでよいかを、確定する時に確かめ直さない。
  action stepAsRead = steps(true, false, false, false, true, false, false)
  // 戻ったと分かった後に口座を直した時だけ、頼み直す。neverStuck も、その条件で数える。
  action stepFixedAfterReturn = steps(false, true, false, false, true, false, false)
  val neverStuckFixedAfter = (attempts.length() > 0 and lives.size() == 0 and account == goodAccount) implies mayRequest(true, false)
  // 結果が分からない振込を、失敗とみなして頼み直す。
  action stepRetryUnknown = steps(false, false, true, false, true, false, false)
  // 結果の知らせを、何回目かを見ずに、最後の振込に記録する。
  action stepReturnToLast = steps(false, false, false, true, true, false, false)
  // 受け付けていなかったという結果を、受け取らない。waitingEnds も、その条件で数える。
  action stepNoRejected = steps(false, false, false, false, false, false, false)
  action learnNoRejected = learn(0, 0, false, false)
  temporal waitingEndsNoRejected = (weakFair(learnNoRejected, attempts) and weakFair(deadlineFirst, attempts)) implies always(firstWaiting implies eventually(not(firstWaiting)))
  // 締め切りの前に聞いた「受け付けていない」という答えで、頼み直す。
  action stepAskEarly = steps(false, false, false, false, true, true, false)
  // 前提を外す。締め切りを過ぎた頼みを、銀行が受け付ける。
  action stepLateAccepted = steps(false, false, false, false, true, false, true)
}
