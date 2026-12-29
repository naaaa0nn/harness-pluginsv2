// 同じ部屋に、重なる要求が来る。a は予約の申込み、again は a と同じ申込みキーでの送り直し、
// b は別の人の予約の申込みか、貸さない時間の指定である。
// b は、a の利用時間が終わる時刻から始まるので、a の清掃時間に重なる。
module RoomConflict {
  pure val REQUESTS = Set("a", "again", "b")
  pure def keyOf(id: str): str = if (id == "again") "a" else id

  var holding: Set[str]          // 部屋の時間をふさいでいる申込みキー。取り消すと消える
  var kept: str -> int           // 申込みキーごとに、残っている予約の数。取り消しても残る
  var views: str -> { looked: bool, free: bool, found: bool, early: bool }   // ロックを取る前に見た答え
  var answers: str -> str        // none、booked、refused
  var started: bool              // a の利用が始まる時刻になったか
  var deniedKept: bool           // 検査用。予約が残っているのに断ったか
  var bookedLate: bool           // 検査用。利用が始まってから、新しい予約を残したか
  var cancelWrong: bool          // 検査用。取消しへの答えを誤ったか

  action init = all {
    holding' = Set(), kept' = Map("a" -> 0, "b" -> 0), started' = false,
    views' = REQUESTS.mapBy(_ => { looked: false, free: false, found: false, early: false }),
    answers' = REQUESTS.mapBy(_ => "none"), deniedKept' = false, bookedLate' = false, cancelWrong' = false,
  }
  action keepAnswers = all { answers' = answers, deniedKept' = deniedKept, bookedLate' = bookedLate }
  action keepChecks = all { keepAnswers, cancelWrong' = cancelWrong }

  def isFree: bool = holding == Set()
  def isKept(id: str): bool = kept.get(keyOf(id)) > 0
  // b の時間は、a の利用が始まる時刻より後に始まる。
  def isEarly(id: str): bool = id == "b" or not(started)

  action look(id: str): bool = all {
    not(views.get(id).looked),
    views' = views.set(id, { looked: true, free: isFree, found: isKept(id), early: isEarly(id) }),
    holding' = holding, kept' = kept, started' = started, keepChecks,
  }
  // 部屋の行をロックした後の処理。found：同じ申込みキーの予約が残っているか。
  action decide(id: str, found: bool, free: bool, early: bool): bool = all {
    views.get(id).looked, answers.get(id) == "none",
    val books = not(found) and free and early
    all {
      holding' = if (books) holding.union(Set(keyOf(id))) else holding,
      kept' = if (books) kept.set(keyOf(id), kept.get(keyOf(id)) + 1) else kept,
      answers' = answers.set(id, if (found or books) "booked" else "refused"),
      deniedKept' = (deniedKept or (not(found or books) and isKept(id))),
      bookedLate' = (bookedLate or (books and id != "b" and started)),
    },
    views' = views, started' = started, cancelWrong' = cancelWrong,
  }
  // a の予約の取消し。mine：予約した本人か。答えは cancelled、already（もう取り消されている）、refused。
  def isCancelled: bool = kept.get("a") > 0 and not(holding.contains("a"))
  // 検査に使う答え。下の cancelAnswer を使わずに書く。
  def expectedCancel(mine: bool): str = if (mine and isCancelled) "already" else if (mine and not(started)) "cancelled" else "refused"
  action cancelBy(mine: bool, answer: str): bool = all {
    kept.get("a") > 0,
    holding' = if (answer == "cancelled") holding.exclude(Set("a")) else holding,
    cancelWrong' = (cancelWrong or answer != expectedCancel(mine)),
    kept' = kept, views' = views, started' = started, keepAnswers,
  }
  // 本人か、もう取り消されているか、利用が始まる時刻より前かを、この順で確かめる。
  def cancelAnswer(mine: bool): str =
    if (not(mine)) "refused" else if (isCancelled) "already" else if (started) "refused" else "cancelled"
  action cancel = cancelBy(true, cancelAnswer(true))
  action start = all { started' = true, holding' = holding, kept' = kept, views' = views, keepChecks }
  action others(id: str): bool = any { look(id), cancel, cancelBy(false, cancelAnswer(false)), start }

  action decideNow(id: str): bool = decide(id, isKept(id), isFree, isEarly(id))
  action step = {
    nondet id = REQUESTS.oneOf()
    any { others(id), decideNow(id) }
  }

  val noOverlap = holding.size() <= 1
  val bookedOnce = Set("a", "b").forall(k => kept.get(k) <= 1)
  val sameAnswer = not(deniedKept)
  val beforeStart = not(bookedLate)
  val rightCancelAnswer = not(cancelWrong)

  run bookedTest = init.then(look("a")).then(decideNow("a")).expect(holding == Set("a") and answers.get("a") == "booked")
  run competingTest = init.then(look("a")).then(look("b")).then(decideNow("a")).then(decideNow("b"))
    .expect(holding == Set("a") and answers.get("b") == "refused")
  // 一度目が確定する前に、送り直しも空きを見ていた。
  run resendTest = init.then(look("a")).then(look("again")).then(decideNow("a")).then(decideNow("again"))
    .expect(kept.get("a") == 1 and answers.get("again") == "booked")
  // 予約を取り消し、別の人が予約し、利用が始まる時刻を過ぎた後に、送り直しが届く。
  run resendLateTest = init.then(look("a")).then(decideNow("a")).then(cancel).then(look("b")).then(decideNow("b")).then(start)
    .then(look("again")).then(decideNow("again")).expect(answers.get("again") == "booked" and kept.get("a") == 1 and holding == Set("b"))
  // 取り消した後に、利用が始まってから同じ取消しが届く。本人には、もう取り消されていると答え、別の人の取消しは断る。
  run cancelAgainTest = init.then(look("a")).then(decideNow("a")).then(cancel).then(start)
    .expect(cancelAnswer(true) == "already" and cancelAnswer(false) == "refused").then(cancel).expect(holding == Set() and rightCancelAnswer)
  // 利用が始まってからの取消しは断る。
  run cancelLateTest = init.then(look("a")).then(decideNow("a")).then(start).expect(cancelAnswer(true) == "refused")
    .then(cancel).expect(holding == Set("a") and rightCancelAnswer)
}
