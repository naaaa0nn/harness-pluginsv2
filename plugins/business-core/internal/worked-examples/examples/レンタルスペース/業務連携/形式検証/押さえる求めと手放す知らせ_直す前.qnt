// 押さえる求めと手放す知らせが、遅れ、入れ替わり、もう一度届くとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「押さえる求めと手放す知らせ.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module time_hold_before {
  type Msg = { n: int, kind: str, app: str, cells: Set[int] }
  pure val APPS: Set[str] = Set("base", "change", "other")
  pure val ACTIVE: Set[str] = Set("waiting", "paying", "agreed")
  pure def sameBooking(a: str, b: str): bool = a != "other" and b != "other"

  // 予約の約束の側
  var status: str -> str       // none、asked 答え待ち、waiting 返事待ち（枠を待つ間を含む）、paying 代金待ち、agreed 成立、ended 終わり
  var wants: str -> Set[int]
  var upcoming: int                // 次に付ける番号
  var sent: Set[Msg]
  // 貸し出せる時間の側
  var done: int                // 処理し終えた最後の番号
  var holds: str -> Set[int]
  var answer: str -> str       // none、yes、no。予約の約束には、遅れて届く
  // 検査のためだけに持つ
  var unfair: bool

  action init = all {
    status' = Map("base" -> "agreed", "change" -> "none", "other" -> "none"),
    wants' = Map("base" -> Set(1, 2), "change" -> Set(2, 3), "other" -> Set()),
    upcoming' = 1, sent' = Set(), done' = 0,
    holds' = Map("base" -> Set(1, 2), "change" -> Set(), "other" -> Set()),
    answer' = Map("base" -> "yes", "change" -> "none", "other" -> "none"), unfair' = false,
  }
  action keepSpace = all { done' = done, holds' = holds, answer' = answer, unfair' = unfair }
  action keepBooking = all { status' = status, wants' = wants, upcoming' = upcoming, sent' = sent }
  action same = all { keepSpace, keepBooking }

  // 予約の約束の側。番号は、受け付けた順に付ける。
  action apply(a: str, cells: Set[int]): bool = all {
    status.get(a) == "none", a == "change" implies status.get("base") == "agreed",
    status' = status.set(a, "asked"), wants' = wants.set(a, cells), upcoming' = upcoming + 1,
    sent' = sent.union(Set({ n: upcoming, kind: "hold", app: a, cells: cells })), keepSpace,
  }
  // 申込みを終わらせ、続きの番号で手放す。
  action finish(a: str): bool = all {
    status' = status.set(a, "ended"), wants' = wants, upcoming' = upcoming + 1,
    sent' = sent.union(Set({ n: upcoming, kind: "release", app: a, cells: wants.get(a) })), keepSpace,
  }
  action hear(a: str): bool = all {
    status.get(a) == "asked", answer.get(a) != "none",
    status' = status.set(a, if (answer.get(a) == "yes") "waiting" else "ended"),
    wants' = wants, upcoming' = upcoming, sent' = sent, keepSpace,
  }
  action giveUp(a: str): bool = all { status.get(a) == "asked", finish(a) }
  action approve(a: str): bool = all {
    status.get(a) == "waiting", status' = status.set(a, "paying"), wants' = wants, upcoming' = upcoming, sent' = sent, keepSpace,
  }
  // 断る、取り下げる、期限が切れる。
  action lapse(a: str): bool = all { status.get(a) == "waiting", finish(a) }
  action moneyFails(a: str): bool = all { status.get(a) == "paying", finish(a) }
  // 代金を受け取れた。変更なら、元の予約が同時に終わり、元の時間を手放す。
  action moneyComes(a: str): bool = all {
    status.get(a) == "paying", wants' = wants, keepSpace,
    status' = if (a == "change") status.set("change", "agreed").set("base", "ended") else status.set(a, "agreed"),
    upcoming' = if (a == "change") upcoming + 1 else upcoming,
    sent' = if (a == "change") sent.union(Set({ n: upcoming, kind: "release", app: "base", cells: wants.get("base") })) else sent,
  }
  // 予約を取り消す。返事を待つ変更があれば、一緒に終わる。変更の代金を待つ間は、取り消せない。
  action cancel(a: str): bool = {
    val withChange = a == "base" and Set("asked", "waiting").contains(status.get("change"))
    all {
      status.get(a) == "agreed", a == "base" implies status.get("change") != "paying", wants' = wants, keepSpace,
      status' = if (withChange) status.set(a, "ended").set("change", "ended") else status.set(a, "ended"),
      upcoming' = if (withChange) upcoming + 2 else upcoming + 1,
      sent' = sent.union(Set({ n: upcoming, kind: "release", app: a, cells: wants.get(a) }))
        .union(if (withChange) Set({ n: upcoming + 1, kind: "release", app: "change", cells: wants.get("change") }) else Set()),
    }
  }

  // 貸し出せる時間の側。
  def blockers(m: Msg): Set[str] =
    APPS.filter(b => b != m.app and not(sameBooking(b, m.app)) and holds.get(b).intersect(m.cells) != Set())
  // 断る理由になるのは、先の番号で押さえ、先の番号では手放していない申込みである。base は最初から押さえている。
  def goodReason(b: str, m: Msg): bool = and {
    b == "base" or sent.exists(x => x.app == b and x.kind == "hold" and x.n < m.n),
    not(sent.exists(x => x.app == b and x.kind == "release" and x.n < m.n)),
  }
  action process(m: Msg): bool = all {
    keepBooking,
    done' = if (m.n > done) m.n else done,
    holds' = if (m.kind == "release") holds.set(m.app, Set())
      else if (blockers(m) == Set()) holds.set(m.app, m.cells) else holds,
    answer' = if (m.kind == "release") answer
      else answer.set(m.app, if (blockers(m) == Set()) "yes" else "no"),
    unfair' = (unfair or (m.kind == "hold" and blockers(m) != Set() and not(blockers(m).exists(b => goodReason(b, m))))),
  }
  // 番号の順に一件ずつ処理する。先の番号が届けば待ち、処理し終えた番号がもう一度届けば何も変えない。
  action receive(m: Msg): bool = all { sent.contains(m), m.n == done + 1, process(m) }
  action receiveAgain(m: Msg): bool = all { sent.contains(m), m.n <= done, same }
  action receiveAny = all { sent != Set(), nondet m = sent.oneOf() any { receive(m), receiveAgain(m) } }
  action receiveNext = all { sent.exists(m => m.n == done + 1), nondet m = sent.oneOf() receive(m) }
  action bookingStep = {
    nondet a = APPS.oneOf()
    nondet cells = Set(Set(1), Set(2), Set(3)).oneOf()
    any {
      apply("other", cells), apply("change", Set(2, 3)), hear(a), giveUp(a), approve(a), lapse(a),
      moneyFails(a), moneyComes(a), cancel(a), same,
    }
  }
  action step = stepAsAgreed
  action stepAsAgreed = any { bookingStep, receiveAny }

  val active = APPS.filter(a => ACTIVE.contains(status.get(a)))
  val activeIsHeld = active.forall(a => holds.get(a) == wants.get(a))
  val noDoublePromise = active.forall(a => active.forall(b =>
    (a != b and not(sameBooking(a, b))) implies wants.get(a).intersect(wants.get(b)) == Set()))
  val deniedWithReason = not(unfair)
  // 左は貸し出せる時間の側、右は予約の約束の側と、届く途中である。
  val held = APPS.filter(a => holds.get(a) != Set())
  val answerOnTheWay = APPS.filter(a => status.get(a) == "asked" and answer.get(a) == "yes")
  val releaseOnTheWay = APPS.filter(a => answer.get(a) == "yes" and status.get(a) == "ended"
    and sent.exists(m => m.app == a and m.kind == "release" and m.n > done))
  val everyHoldExplained = held.size() == active.size() + answerOnTheWay.size() + releaseOnTheWay.size()

  // 収束。前提は四つである。
  //   前提1 次の番号の知らせは、いつか届く。届いたと分かるまで伝え、5分たてば丹羽が確かめることが支える。
  //   前提2 答えを待つ申込みは、いつか終わる。答えが届くか、5分であきらめることが支える。
  //   前提3 返事を待つ申込みは、いつか終わる。返事の期限が支える。
  //   前提4 代金を待つ申込みは、いつか終わる。1時間か始まりの時刻であきらめることが支える。
  val settled = done == upcoming - 1 and held == APPS.filter(a => status.get(a) == "agreed")
    and APPS.forall(a => Set("none", "agreed", "ended").contains(status.get(a)))
  action giveUpAny = any { giveUp("change"), giveUp("other") }
  action lapseAny = any { lapse("change"), lapse("other") }
  action moneyFailsAny = any { moneyFails("change"), moneyFails("other") }
  temporal arrives = weakFair(receiveNext, done)
  temporal answersEnd = weakFair(giveUpAny, status)
  temporal waitingEnds = weakFair(lapseAny, status)
  temporal moneyEnds = weakFair(moneyFailsAny, status)
  temporal settles = (arrives and answersEnd and waitingEnds and moneyEnds) implies eventually(always(settled))
  temporal settlesWithoutArrival = (answersEnd and waitingEnds and moneyEnds) implies eventually(always(settled))
  temporal settlesWithoutGivingUp = (arrives and waitingEnds and moneyEnds) implies eventually(always(settled))
  temporal settlesWithoutDeadline = (arrives and answersEnd and moneyEnds) implies eventually(always(settled))
  temporal settlesWithoutMoneyLimit = (arrives and answersEnd and waitingEnds) implies eventually(always(settled))
  // settles が空でないことを確かめるための、誤った主張である。
  temporal neverReleased = (arrives and answersEnd and waitingEnds and moneyEnds) implies always(not(sent.exists(m => m.kind == "release")))

  // 番号を見ずに、届いた順に処理する。同じ知らせがもう一度届けば、処理し直す。
  action receiveAsArrived = all { sent != Set(), nondet m = sent.oneOf() process(m) }
  action stepAsArrived = any { bookingStep, receiveAsArrived }
  // 貸し出せる時間が、承認を受け付けたかを知らずに、返事の期限を自分で数えて空ける。
  action spaceExpires(a: str): bool = all {
    a != "base", holds.get(a) != Set(), holds' = holds.set(a, Set()), done' = done, answer' = answer, unfair' = unfair, keepBooking,
  }
  action stepSpaceExpires = any { bookingStep, receiveAny, spaceExpires("change"), spaceExpires("other") }
  // 期限が来たら、代金を待つ申込みの時間を手放すと伝える。申込みは終わらせない。
  action releaseWhilePaying(a: str): bool = all {
    status.get(a) == "paying", not(sent.exists(m => m.app == a and m.kind == "release")),
    status' = status, wants' = wants, upcoming' = upcoming + 1,
    sent' = sent.union(Set({ n: upcoming, kind: "release", app: a, cells: wants.get(a) })), keepSpace,
  }
  action stepReleaseWhilePaying = any { bookingStep, receiveAny, releaseWhilePaying("change"), releaseWhilePaying("other") }
  // どの申込みかではなく、時間を伝えて手放す。その人のどの申込みからも、その時間が抜ける。
  action processByTime(m: Msg): bool = all {
    m.kind == "release", keepBooking, done' = m.n, answer' = answer, unfair' = unfair,
    holds' = holds.keys().mapBy(b => if (b == m.app or sameBooking(b, m.app)) holds.get(b).exclude(m.cells) else holds.get(b)),
  }
  action receiveByTime = all {
    sent.exists(m => m.n == done + 1),
    nondet m = sent.oneOf()
    all { m.n == done + 1, any { processByTime(m), all { m.kind == "hold", process(m) } } }
  }
  action stepReleaseByTime = any { bookingStep, receiveByTime }
  // 申込みが成立しなかったことを、貸し出せる時間に伝えない。
  action forget(a: str): bool = all {
    status.get(a) == "waiting", status' = status.set(a, "ended"), wants' = wants, upcoming' = upcoming, sent' = sent, keepSpace,
  }
  action stepForgetRelease = any { bookingStep, receiveAny, forget("change"), forget("other") }
  // 5分であきらめた後に「押さえた」と届いたら、申込みを生き返らせる。
  action revive(a: str): bool = all {
    status.get(a) == "ended", answer.get(a) == "yes", status' = status.set(a, "waiting"), wants' = wants, upcoming' = upcoming, sent' = sent, keepSpace,
  }
  action stepReviveLate = any { bookingStep, receiveAny, revive("other") }
  // 変更を求める時に、元の時間を先に手放す。
  action applyAfterRelease = all {
    status.get("change") == "none", status.get("base") == "agreed", status' = status.set("change", "asked"), wants' = wants, upcoming' = upcoming + 2,
    sent' = sent.union(Set({ n: upcoming, kind: "release", app: "base", cells: wants.get("base") }, { n: upcoming + 1, kind: "hold", app: "change", cells: wants.get("change") })), keepSpace,
  }
  action stepReleaseOldFirst = any { bookingStep, receiveAny, applyAfterRelease }
}
