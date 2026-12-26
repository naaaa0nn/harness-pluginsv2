// 農園の返事、期限の到来、辞退、取りやめの求め、正午の判定が重なっても、箱を出す農園が一つか（直した後）。
//
// 確かめる決まりと、性質の名前：
//   BDD-FARM-SOURCING-005「依頼が返事待ちであること」が確定までに変わる   oneAliveRequest、endedRequestStays
//   BDD-FARM-SOURCING-006「手配が終わっていないこと」が確定までに変わる   endedHasNoFarm、endedSourcingStays
//   永続化「一緒に確定すること：依頼の状態と、手配の状態」                 sourcingMatchesRequest
//
// 一つの判定を、行を読む一歩と、確定する一歩に分ける。間に、ほかの判定が先に確定できる。
// 直した後は、依頼が返事待ちでなくなっていれば返事を拒み、手配は確定の時点の状態で判定し直す。
// 判定し直した時に、箱が出たかをまだ確かめていない農園が引き受けていれば、その農園に確かめるところからやり直す。
// 農園が箱を渡すことと、その知らせを受けることも、別の一歩に分ける。
//
// 捨てたもの：品、箱の数、時刻の長さ、別の手配。late の意味は「箱を出す農園.qnt」と同じである。
//
// **違反なしは、確かめた農園が、その後に箱を出さないときだけ成り立つ。** 取りやめでは、農園が電話で、
// 出荷札を使わないと約束する。正午は集荷が終わった後なので、控えで確かめた後に箱は出ない。
// stepBoxLeavesAfterCall は、この約束を外した形である。
//
//   quint verify "返事と期限と取りやめが重なったとき.qnt" --backend=tlc --invariants oneAliveRequest endedHasNoFarm endedSourcingStays endedRequestStays sourcingMatchesRequest   → 違反なし
//   quint verify "返事と期限と取りやめが重なったとき.qnt" --backend=tlc --step=stepBoxLeavesAfterCall --invariants endedHasNoFarm
//     → 違反。箱が出ていないと確かめた後に農園が箱を渡すと、止めたか用意できないと決めた注文の箱が出る。
//   quint test "返事と期限と取りやめが重なったとき.qnt"   → 前件に届く例。読んだ後に行が変わる
module sourcingOverlap {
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

  // 二歩目：確定する。読んだ行ではなく、確定の時点の行で判定し直す。
  def notYetAsked(r: Read): bool = Set("stop", "noon").contains(r.what) and
    FARMS.exists(f => rows.request.get(f) == "accepted" and r.seen.request.get(f) != "accepted")
  action commit(r: Read): bool = {
    val after = if (notYetAsked(r)) rows else judge(rows, r, late)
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

  action commitAny = all { reads != Set(), { nondet r = reads.oneOf() commit(r) } }
  action handling = {
    nondet f = FARMS.oneOf()
    nondet what = Set("ask", "accept", "end", "withdraw", "ship", "stop", "noon").oneOf()
    any { read(what, f), commitAny, timePasses, stutter }
  }
  action step = { nondet f = FARMS.oneOf() any { handling, all { not(held(f)), farmShips(f) } } }
  action stepBoxLeavesAfterCall = { nondet f = FARMS.oneOf() any { handling, farmShips(f) } }

  val oneAliveRequest = aliveIn(rows).union(boxes).size() <= 1
  val endedHasNoFarm = and {
    results != Set() implies aliveIn(rows) == Set(),
    (rows.state == "none" or rows.state == "stopped") implies boxes == Set(),
  }
  val endedSourcingStays = results.size() <= 1 and results.forall(r => r == rows.state)
  val endedRequestStays = everEnded.forall(f => rows.request.get(f) == "ended")
  val sourcingMatchesRequest = (rows.state == "ready") == FARMS.exists(f => rows.request.get(f) == "accepted")

  // 前件に届く例
  pure def asRead(what: str, f: int, state: str, one: str, two: str): Read =
    { what: what, farm: f, seen: { state: state, request: Map(1 -> one, 2 -> two, 3 -> "new") }, boxSeen: false }
  action firstAsked = all {
    rows' = { state: "searching", request: Map(1 -> "waiting", 2 -> "new", 3 -> "new") }, reads' = Set(), boxes' = Set(),
    late' = false, results' = Set(), everEnded' = Set(),
  }
  // BDD-FARM-SOURCING-005：引き受けの判定が返事待ちと読んだ後に、期限の到来が先に確定し、次の農園に頼む。
  run acceptMeetsExpiryTest =
    firstAsked.then(read("accept", 1)).then(read("end", 1))
      .then(commit(asRead("end", 1, "searching", "waiting", "new"))).then(commit(asRead("accept", 1, "searching", "waiting", "new")))
      .expect(rows == { state: "searching", request: Map(1 -> "ended", 2 -> "waiting", 3 -> "new") })
  // BDD-FARM-SOURCING-006：取りやめの判定が一軒目の返事待ちを読んだ後に、一軒目が断り、二軒目に頼む。二軒目の依頼も終わる。
  run stopMeetsNextRequestTest =
    firstAsked.then(read("stop", 1)).then(read("end", 1))
      .then(commit(asRead("end", 1, "searching", "waiting", "new"))).then(commit(asRead("stop", 1, "searching", "waiting", "new")))
      .expect(rows == { state: "stopped", request: Map(1 -> "ended", 2 -> "ended", 3 -> "new") })
  // 引き受けの判定が返事待ちと読んだ後に、取りやめが先に確定する。引き受けは拒まれる。
  run acceptMeetsStopTest =
    firstAsked.then(read("accept", 1)).then(read("stop", 1))
      .then(commit(asRead("stop", 1, "searching", "waiting", "new"))).then(commit(asRead("accept", 1, "searching", "waiting", "new")))
      .expect(rows.state == "stopped" and aliveIn(rows) == Set())
  // BDD-FARM-SOURCING-004：農園が箱を渡した後、その知らせより先に取りやめの求めを扱う。出荷したになる。
  run stopFindsBoxOutTest =
    firstAsked.then(read("accept", 1)).then(commit(asRead("accept", 1, "searching", "waiting", "new"))).then(farmShips(1))
      .then(read("stop", 1)).then(commit({ ...asRead("stop", 1, "ready", "accepted", "new"), boxSeen: true }))
      .expect(rows.state == "shipped" and boxes == Set(1))
}
