// 農園の返事、期限の到来、辞退、取りやめの求め、正午の判定が重なっても、箱を出す農園が一つか（直す前）。
// 状態、性質と決まりの対応、置いた前提、捨てたものは「返事と期限と取りやめが重なったとき.qnt」と同じである。
// 確定の時点で判定し直す決まりを、判定の種類ごとに一つだけ外す。外した判定は、読んだ行で決めたとおりに確定する。
//
//   quint verify "返事と期限と取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepAcceptAsRead --invariants oneAliveRequest
//     → 違反。期限が過ぎて次の農園に頼んだ後に、終わった農園の引き受けが確定する（BDD-FARM-SOURCING-005）。
//   quint verify "返事と期限と取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepAcceptAsRead --invariants endedRequestStays
//     → 違反。終わった依頼が、引き受けたになって生き返る（BDD-FARM-SOURCING-005）。
//   quint verify "返事と期限と取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepEndAsRead --invariants sourcingMatchesRequest
//     → 違反。引き受けが確定した後に期限の到来が確定し、手配の状態と依頼が食い違う（BDD-FARM-SOURCING-005）。
//   quint verify "返事と期限と取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepStopAsRead --invariants endedHasNoFarm
//     → 違反。読んだ後に次の農園へ頼んだ依頼が、止めた手配に残る（BDD-FARM-SOURCING-006）。
//   quint verify "返事と期限と取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepStopAsRead --invariants endedSourcingStays
//     → 違反。終わった手配が、止めたへ移る（BDD-FARM-SOURCING-006）。
//   quint verify "返事と期限と取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepNoonAsRead --invariants endedSourcingStays
//     → 違反。終わった手配が、用意できないへ移る（BDD-FARM-SOURCING-006）。
//   quint verify "返事と期限と取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepWithdrawAsRead --invariants endedHasNoFarm
//     → 違反。止めた手配で、辞退の判定が次の農園に頼む（BDD-FARM-SOURCING-006）。
//   quint verify "返事と期限と取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepAskAsRead --invariants endedHasNoFarm
//     → 違反。止めた手配で、最初の農園に頼む（BDD-FARM-SOURCING-006）。
//   quint verify "返事と期限と取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepWithoutCall --invariants endedHasNoFarm
//     → 違反。箱が出たのに、知らせがまだ届いていない手配を、止めたか用意できないとする（状態不変条件2）。
//   quint verify "返事と期限と取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepNewFarmNotCalled --invariants endedHasNoFarm
//     → 違反。読んだ後に引き受けた農園へ確かめ直さないと、その農園の箱が出ている（状態不変条件2）。
//   quint verify "返事と期限と取りやめが重なったとき_直す前.qnt" --backend=tlc --step=stepShipAsRead --invariants oneAliveRequest endedHasNoFarm endedSourcingStays endedRequestStays sourcingMatchesRequest
//     → 違反なし。箱が出た後に先に確定しうるのは、止めることと正午だけで、どちらも農園に確かめて出荷したにするからである。
module sourcingOverlapBefore {
  pure val FARMS: Set[int] = Set(1, 2, 3)   // 頼む順
  type Rows = { state: str, request: int -> str }              // 手配の行と、依頼の行
  type Read = { what: str, farm: int, seen: Rows, boxSeen: bool }   // 判定の途中のもの。boxSeen は、箱が出ていると農園から聞いたこと

  var rows: Rows
  var reads: Set[Read]        // 読んだが、まだ確定していない判定
  var boxes: Set[int]         // 実際に箱を運送会社に渡した農園
  var late: bool              // これから頼んでも、返事が前日の正午に間に合わない
  var results: Set[str]       // 手配が終わった時の状態の控え。注文の側に知らせた結果でもある
  var everEnded: Set[int]     // 依頼が一度でも終わった農園

  pure def aliveIn(r: Rows): Set[int] = FARMS.filter(f => Set("waiting", "accepted").contains(r.request.get(f)))
  pure def unaskedIn(r: Rows): Set[int] = FARMS.filter(f => r.request.get(f) == "new")
  pure def open(r: Rows): bool = r.state == "searching" or r.state == "ready"

  action init = all {
    rows' = { state: "searching", request: FARMS.mapBy(_ => "new") }, reads' = Set(), boxes' = Set(),
    late' = false, results' = Set(), everEnded' = Set(),
  }

  // 次の農園に頼む。頼む農園が無ければ、用意できないにする。前の依頼を終えることと一緒に確定する。
  pure def askNext(r: Rows, tooLate: bool): Rows =
    if (tooLate or unaskedIn(r) == Set()) { state: "none", request: r.request }
    else { state: "searching", request: FARMS.mapBy(f => if (unaskedIn(r).contains(f) and unaskedIn(r).forall(g => f <= g)) "waiting" else r.request.get(f)) }
  pure def endAll(r: Rows, value: str): Rows =
    { state: value, request: FARMS.mapBy(f => if (aliveIn(r).contains(f)) "ended" else r.request.get(f)) }

  // 読んだ行から、次の行を決める（業務知識「行為と反応」）。受けない判定は、行を変えない。
  pure def judge(now: Rows, r: Read, tooLate: bool): Rows =
    if (r.what == "ask") (if (now.state == "searching" and aliveIn(now) == Set()) askNext(now, tooLate) else now)
    else if (r.what == "accept") (if (now.request.get(r.farm) == "waiting") { state: "ready", request: now.request.set(r.farm, "accepted") } else now)
    else if (r.what == "end") (if (now.request.get(r.farm) == "waiting") askNext({ ...now, request: now.request.set(r.farm, "ended") }, tooLate) else now)
    else if (r.what == "withdraw") (if (now.request.get(r.farm) == "accepted") askNext({ ...now, request: now.request.set(r.farm, "ended") }, tooLate) else now)
    else if (r.what == "ship") (if (now.request.get(r.farm) == "accepted") endAll(now, "shipped") else now)
    else if (not(open(now))) now
    else if (r.boxSeen) endAll(now, "shipped")
    else endAll(now, if (r.what == "stop") "stopped" else "none")

  // 一歩目：手配と依頼の行を読む。取りやめの求めと正午では、引き受けた農園に、箱が出たかも確かめる。
  // 重なる判定は二つまでとした。調べる回数の上限であり、業務の上限ではない。
  pure def canStart(now: Rows, what: str, f: int, out: Set[int], tooLate: bool): bool =
    if (what == "ask") f == 1 and now.state == "searching" and aliveIn(now) == Set()
    else if (what == "accept" or what == "end") now.request.get(f) == "waiting"
    else if (what == "withdraw") now.request.get(f) == "accepted" and not(out.contains(f))
    else if (what == "ship") now.request.get(f) == "accepted" and out.contains(f)
    else if (what == "noon") f == 1 and open(now) and tooLate
    else f == 1 and open(now)
  action read(what: str, f: int): bool = all {
    canStart(rows, what, f, boxes, late), reads.size() < 2,
    reads' = reads.union(Set({
      what: what, farm: f, seen: rows,
      boxSeen: Set("stop", "noon").contains(what) and FARMS.exists(g => rows.request.get(g) == "accepted" and boxes.contains(g)),
    })),
    rows' = rows, boxes' = boxes, late' = late, results' = results, everEnded' = everEnded,
  }

  // 二歩目：確定する。確定の時点の行で判定し直すが、asRead に挙げた判定だけは、読んだ行で決めたとおりに確定する。
  def notYetAsked(r: Read): bool = Set("stop", "noon").contains(r.what) and
    FARMS.exists(f => rows.request.get(f) == "accepted" and r.seen.request.get(f) != "accepted")
  action commit(r: Read, asRead: Set[str]): bool = {
    val base = if (asRead.contains(r.what)) r.seen else rows
    val read = if (asRead.contains("withoutCall")) { ...r, boxSeen: false } else r
    val decided = if (notYetAsked(r) and not(asRead.contains(r.what)) and not(asRead.contains("newFarmNotCalled"))) base else judge(base, read, late)
    val after = {
      state: if (decided.state != base.state) decided.state else rows.state,
      request: FARMS.mapBy(f => if (decided.request.get(f) != base.request.get(f)) decided.request.get(f) else rows.request.get(f)),
    }
    all {
      reads.contains(r),
      rows' = after, reads' = reads.exclude(Set(r)), boxes' = boxes, late' = late,
      results' = if (open(after)) results else results.union(Set(after.state)),
      everEnded' = everEnded.union(FARMS.filter(f => after.request.get(f) == "ended")),
    }
  }

  // 農園が箱を運送会社に渡す。出荷札を持つ農園だけが出し、辞退を伝えた農園は出さない。
  action farmShips(f: int): bool = all {
    rows.request.get(f) == "accepted", reads.forall(r => not(r.what == "withdraw" and r.farm == f)),
    boxes' = boxes.union(Set(f)), rows' = rows, reads' = reads, late' = late, results' = results, everEnded' = everEnded,
  }
  // 置いた前提：箱が出ていないと確かめた農園は、その判定が確定するまで、箱を出さない。
  def held(f: int): bool = reads.exists(r => Set("stop", "noon").contains(r.what) and r.seen.request.get(f) == "accepted" and not(r.boxSeen))
  action timePasses = all { late' = true, rows' = rows, reads' = reads, boxes' = boxes, results' = results, everEnded' = everEnded }
  action stutter = all { late' = late, rows' = rows, reads' = reads, boxes' = boxes, results' = results, everEnded' = everEnded }

  action stepWith(asRead: Set[str]): bool = {
    nondet f = FARMS.oneOf()
    nondet what = Set("ask", "accept", "end", "withdraw", "ship", "stop", "noon").oneOf()
    any {
      read(what, f), all { reads != Set(), { nondet r = reads.oneOf() commit(r, asRead) } }, timePasses, stutter,
      all { not(held(f)), farmShips(f) },
    }
  }
  action step = stepAcceptAsRead
  action stepAcceptAsRead = stepWith(Set("accept"))
  action stepEndAsRead = stepWith(Set("end"))
  action stepWithdrawAsRead = stepWith(Set("withdraw"))
  action stepAskAsRead = stepWith(Set("ask"))
  action stepShipAsRead = stepWith(Set("ship"))
  action stepStopAsRead = stepWith(Set("stop"))
  action stepNoonAsRead = stepWith(Set("noon"))
  // 箱が出たかを、農園に確かめずに止めるか、用意できないとする。
  action stepWithoutCall = stepWith(Set("withoutCall"))
  // 判定し直した時に、まだ確かめていない農園が引き受けていても、確かめ直さない。
  action stepNewFarmNotCalled = stepWith(Set("newFarmNotCalled"))

  val oneAliveRequest = aliveIn(rows).union(boxes).size() <= 1
  val endedHasNoFarm = and {
    results != Set() implies aliveIn(rows) == Set(),
    (rows.state == "none" or rows.state == "stopped") implies boxes == Set(),
  }
  val endedSourcingStays = results.size() <= 1 and results.forall(r => r == rows.state)
  val endedRequestStays = everEnded.forall(f => rows.request.get(f) == "ended")
  val sourcingMatchesRequest = (rows.state == "ready") == FARMS.exists(f => rows.request.get(f) == "accepted")
}
