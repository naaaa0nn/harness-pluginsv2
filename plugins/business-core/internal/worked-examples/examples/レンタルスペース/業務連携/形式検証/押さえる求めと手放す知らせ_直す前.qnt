// 押さえる求めと手放す知らせが、遅れ、入れ替わり、もう一度届く（直す前）。
// 確かめる決まり：時間を押さえて手放すまでの業務連携の「業務領域間で満たす不変条件」。
// 区画と申込みの意味、捨てたものは「押さえる求めと手放す知らせ.qnt」と同じである。違うのは、下の五つの形だけである。
//
//   既定の step             番号を見ず、届いた順に処理する
//   stepSpaceExpires        貸し出せる時間が、返事の期限を自分で数えて空ける
//   stepReleaseWhilePaying  代金を受け取れたか分からないうちに、時間を手放す
//   stepReleaseByTime       手放す時に、申込みではなく時間を伝える
//   stepForgetRelease       申込みが成立しなかったことを、貸し出せる時間に伝えない
//
//   quint verify "押さえる求めと手放す知らせ_直す前.qnt" --backend=tlc --invariants deniedWithReason → 違反。先に受け付けた人が断られる
//   quint verify "押さえる求めと手放す知らせ_直す前.qnt" --backend=tlc --invariants everyHoldExplained → 違反。手放した時間を、もう一度押さえる
//   quint verify "押さえる求めと手放す知らせ_直す前.qnt" --backend=tlc --step=stepSpaceExpires --invariants noDoublePromise → 違反
//   quint verify "押さえる求めと手放す知らせ_直す前.qnt" --backend=tlc --step=stepReleaseWhilePaying --invariants noDoublePromise → 違反
//   quint verify "押さえる求めと手放す知らせ_直す前.qnt" --backend=tlc --step=stepReleaseByTime --invariants noDoublePromise → 違反
//   quint verify "押さえる求めと手放す知らせ_直す前.qnt" --backend=tlc --step=stepForgetRelease --invariants everyHoldExplained → 違反
//   同じ四つの step で、--invariants activeIsHeld も調べる。stepForgetRelease のほかは違反する
module time_hold {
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
  // 番号を見ずに、届いたものをそのまま処理する。同じ知らせがもう一度届いても、処理し直す。
  action receiveAsArrived = all { sent != Set(), nondet m = sent.oneOf() process(m) }
  // ここから下の四つの形では、番号の順に処理する。
  action receiveInOrder = all { sent.exists(m => m.n == done + 1), nondet m = sent.oneOf() all { m.n == done + 1, process(m) } }
  action bookingStep = {
    nondet a = APPS.oneOf()
    nondet cells = Set(Set(1), Set(2), Set(3)).oneOf()
    any {
      apply("other", cells), apply("change", Set(2, 3)), hear(a), giveUp(a), approve(a), lapse(a),
      moneyFails(a), moneyComes(a), cancel(a), same,
    }
  }
  action step = any { bookingStep, receiveAsArrived }
  // 貸し出せる時間は、承認を受け付けたかを知らずに、押さえた時間を空ける。
  action spaceExpires(a: str): bool = all {
    a != "base", holds.get(a) != Set(), holds' = holds.set(a, Set()), done' = done, answer' = answer, unfair' = unfair, keepBooking,
  }
  action stepSpaceExpires = any { bookingStep, receiveInOrder, spaceExpires("change"), spaceExpires("other") }
  // 期限が来たので、代金を待つ申込みの時間を手放すと伝える。申込みは終わらせない。
  action releaseWhilePaying(a: str): bool = all {
    status.get(a) == "paying", not(sent.exists(m => m.app == a and m.kind == "release")),
    status' = status, wants' = wants, upcoming' = upcoming + 1,
    sent' = sent.union(Set({ n: upcoming, kind: "release", app: a, cells: wants.get(a) })), keepSpace,
  }
  action stepReleaseWhilePaying = any { bookingStep, receiveInOrder, releaseWhilePaying("change"), releaseWhilePaying("other") }
  // 伝えられた時間を、その人のどの申込みからも外す。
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
  action forget(a: str): bool = all {
    status.get(a) == "waiting", status' = status.set(a, "ended"), wants' = wants, upcoming' = upcoming, sent' = sent, keepSpace,
  }
  action stepForgetRelease = any { bookingStep, receiveInOrder, forget("change"), forget("other") }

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
}
