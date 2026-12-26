// 振込が戻るか、結果が分からなくなっても、同じ支払明細の額を二度払わず、払えないまま止まることも無いか（直す前）。
// 状態、数、捨てたもの、性質と決まりの対応は「振込の戻りと頼み直し.qnt」と同じである。決まりを一つだけ変えた五つの案を並べる。
//
//   quint run "振込の戻りと頼み直し_直す前.qnt" --step=stepRetryUnknown --invariant=paidAtMostOnce
//     → 違反。結果が分からない振込を失敗とみなして頼み直すと、前の振込も入金される（BDD-HOST-PAYOUT-016）。
//   quint run "振込の戻りと頼み直し_直す前.qnt" --step=stepAsRead --invariant=paidAtMostOnce
//     → 違反。二つの依頼が、どちらも「戻っていない振込は無い」と読んだまま頼む（BDD-HOST-PAYOUT-022）。
//   quint run "振込の戻りと頼み直し_直す前.qnt" --step=stepReturnToLast --invariant=paidAtMostOnce
//     → 違反。1回目が戻ったという二度目の知らせを、2回目の結果として記録する（BDD-HOST-PAYOUT-024）。
//   quint run "振込の戻りと頼み直し_直す前.qnt" --step=stepFixedAfterReturn --invariant=neverStuck
//     → 違反。戻ったと分かる前に貸す人が口座を直していると、いつまでも頼み直せない（BDD-HOST-PAYOUT-027）。
//   quint verify "振込の戻りと頼み直し_直す前.qnt" --backend=tlc --step=stepNoRejected --temporal=waitingEnds
//     → 違反。銀行が受け付けていなかった振込の扱いが無いと、結果を待ち続ける（BDD-HOST-PAYOUT-026）。
module transfer_retry_before {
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
  action step = stepRetryUnknown
  // 案1：結果が分からない振込を、失敗とみなす。
  action stepRetryUnknown = steps(false, false, true, false, true)
  // 案2：読んだまま確定する。
  action stepAsRead = steps(true, false, false, false, true)
  // 案3：知らせが何回目の振込についてかを見ず、最後の振込の結果にする。
  action stepReturnToLast = steps(false, false, false, true, true)
  // 案4：戻ったと分かった後に口座を直した時だけ、頼み直す。
  action stepFixedAfterReturn = steps(false, true, false, false, true)
  // 案5：銀行が受け付けていなかったという結果を、受け取らない。
  action stepNoRejected = steps(false, false, false, false, false)

  val paidAtMostOnce = attempts.indices().filter(i => attempts[i].bank == "landed").size() <= 1
  val oneLive = lives.size() <= 1
  // 最初の振込の結果を待つ状態は、銀行に確かめ続ければ、いつか終わる（活性）。知らせの一歩だけに弱い公平性を置く。
  action learnFirst = learn(0, 0, false)
  val firstWaiting = attempts.length() > 0 and attempts[0].known == "waiting"
  temporal waitingEnds = weakFair(learnFirst, (attempts, goodAccount, account, requests)) implies always(firstWaiting implies eventually(not(firstWaiting)))
  val neverStuck = (attempts.length() > 0 and lives.size() == 0 and account == goodAccount) implies mayRequest(true, false)
}
