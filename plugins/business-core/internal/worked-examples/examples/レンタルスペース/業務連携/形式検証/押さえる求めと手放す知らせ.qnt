// 押さえる求めと手放す知らせが、遅れ、入れ替わり、もう一度届く（直した後）。
// 確かめる決まり：時間を押さえて手放すまでの業務連携の「業務領域間で満たす不変条件」。
//
// 部屋は一つ、時間は連続する三つの区画 1、2、3 である。区画には清掃の時間も含める。
//   base   すでに成立している予約。区画1と2。鷲尾の元の予約に当たる
//   change 同じ人の変更の申込み。区画2と3。元の予約と区画2が重なる
//   other  別の人の申込み。どれか一つの区画を求める
// 捨てたもの：時刻、値段、清掃の時間の長さ、外の予定（「外の予定と承認の行き違い.qnt」で調べる）。
// 二つの業務領域は、互いの変数を読まない。貸し出せる時間が知るのは届いた求めだけ、予約の約束が知るのは届いた答えだけである。
// 送った知らせは消えずに残るので、いつでも、何度でも、どの順でも届きうる。
//
//   安全性 activeIsHeld      待っているか成立している申込みの時間は、空いていない
//   安全性 noDoublePromise   別々の人の、待っているか成立している申込みは、重ならない
//   順番   deniedWithReason  断るのは、先に受け付けた、まだ手放していない申込みと重なるときだけである
//   内訳   everyHoldExplained 押さえている件数の等式が合う
//   収束   settles           途中の件数がいつか0になり、押さえているのは成立した予約だけになる
//
//   quint verify "押さえる求めと手放す知らせ.qnt" --backend=tlc --invariants activeIsHeld noDoublePromise deniedWithReason everyHoldExplained → 違反なし
//   quint verify "押さえる求めと手放す知らせ.qnt" --backend=tlc --temporal settles → 違反なし
//   前提を一つずつ外した settlesWithoutArrival、settlesWithoutGivingUp、settlesWithoutDeadline、settlesWithoutMoneyLimit → どれも違反
//   quint verify "押さえる求めと手放す知らせ.qnt" --backend=tlc --temporal neverReleased → 違反。前提がすべて成り立っても、手放す場面は起きる
//   quint test "押さえる求めと手放す知らせ.qnt" → 場面に届く例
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
  action step = any { bookingStep, receiveAny }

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

  pure def hold(k: int, a: str, c: Set[int]): Msg = { n: k, kind: "hold", app: a, cells: c }
  pure def release(k: int, a: str, c: Set[int]): Msg = { n: k, kind: "release", app: a, cells: c }
  // 11月3日の鷲尾：変更が成立し、元の予約を手放しても、重なる区画2は空かない。
  run changeAgreedTest =
    init.then(apply("change", Set(2, 3))).then(receive(hold(1, "change", Set(2, 3)))).expect(held.size() == 2)
      .then(hear("change")).then(approve("change")).then(moneyComes("change")).then(receive(release(2, "base", Set(1, 2))))
      .expect(settled and holds.get("change") == Set(2, 3))
      .then(apply("other", Set(2))).then(receive(hold(3, "other", Set(2)))).expect(answer.get("other") == "no")
  // 11月2日の鷲尾：枠を取れず、変更だけが終わる。押さえる求めがもう一度届いても、押さえ直さない。
  run changeFailsTest =
    init.then(apply("change", Set(2, 3))).then(receive(hold(1, "change", Set(2, 3)))).then(hear("change")).then(lapse("change"))
      .then(receive(release(2, "change", Set(2, 3)))).then(receiveAgain(hold(1, "change", Set(2, 3))))
      .expect(settled and held == Set("base"))
  // 10月22日の三宅：代金を待つ間に、重なる申込みが来る。断る。
  run deniedWhilePayingTest =
    init.then(apply("change", Set(2, 3))).then(receive(hold(1, "change", Set(2, 3)))).then(hear("change")).then(approve("change"))
      .then(apply("other", Set(3))).then(receive(hold(2, "other", Set(3)))).expect(answer.get("other") == "no" and not(unfair))
      .then(hear("other")).then(moneyComes("change")).expect(noDoublePromise)
  // 期限切れの後に申し込む。後の番号が先に届いても、先の番号を待つ。
  run waitsForReleaseTest =
    init.then(apply("change", Set(2, 3))).then(receive(hold(1, "change", Set(2, 3)))).then(hear("change")).then(lapse("change"))
      .then(apply("other", Set(3))).then(receive(hold(3, "other", Set(3)))).fail()
  run releasedThenAppliedTest =
    init.then(apply("change", Set(2, 3))).then(receive(hold(1, "change", Set(2, 3)))).then(hear("change")).then(lapse("change"))
      .then(apply("other", Set(3))).then(receive(release(2, "change", Set(2, 3)))).then(receive(hold(3, "other", Set(3))))
      .expect(answer.get("other") == "yes")
  // 10月8日：先に受け付けた野々村が通り、沢渡の延長は断られる。
  run firstComesFirstTest =
    init.then(apply("other", Set(3))).then(apply("change", Set(2, 3))).then(receive(hold(1, "other", Set(3))))
      .then(receive(hold(2, "change", Set(2, 3)))).expect(answer.get("other") == "yes" and answer.get("change") == "no")
  // 答えを待たずにあきらめた後で、押さえたと答えが出る。手放して片付く。
  run gaveUpTest =
    init.then(apply("other", Set(3))).then(giveUp("other")).then(receive(hold(1, "other", Set(3)))).expect(held.size() == 2)
      .then(receive(release(2, "other", Set(3)))).expect(settled and held == Set("base"))
}
