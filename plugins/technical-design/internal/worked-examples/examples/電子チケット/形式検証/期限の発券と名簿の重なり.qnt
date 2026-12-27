// 期限の発券が二度動くか途中で止まり、売ることや中止と重なっても、券を一度だけ発券し、載せ漏れの無い今日の名簿だけで入口を開けるか。
// 確かめる手順：ソフトウェアアーキテクチャの FAIL-8 と FAIL-3、RULE-7、RULE-8、RULE-9、RULE-17。
//
//   issuedOnce           どの券も、発券は一度だけである
//   nobodyMissing        入口を開けた端末の名簿に、売れた券がすべて載っている。中止で使えない券は除く
//   onlyTodaysList       入口を開けた端末の名簿は、今日の日付で、欠けていない
//   noListAfterCancel    中止にした日の名簿は作らない
//   finishes             いつか起動し直されるなら、発券は、いつか終わる
//
// 券は三枚である。1と2は、もう売れて、まだ発券していない。3は、売り終える前日の21時の直前に買われる。
// 買う処理は、21時の前だと判定する一歩と、購入を確定する一歩に分けた。間に21時を過ぎることがある。
// 発券は、21時を過ぎれば期限の処理が、その前なら持ち主が始める。どちらも同じ手順なので、いつでも始まりうるとした。
// 発券の処理は、二つまで同時に動き、どこでも止まる。名簿を渡す途中で切れることも、何度でもある。前の日の名簿は、いつも端末に残っている。
//
//   quint verify "期限の発券と名簿の重なり.qnt" --backend=tlc --invariants issuedOnce nobodyMissing onlyTodaysList noListAfterCancel → 違反なし
//   quint verify "期限の発券と名簿の重なり.qnt" --backend=tlc --temporal finishes → 違反なし
//   quint test "期限の発券と名簿の重なり.qnt"
module issue_and_list {
  pure val OLD: Set[int] = Set(1, 2)
  pure val LATE: int = 3
  pure val JOBS: Set[str] = Set("x", "y")
  type Roll = { day: str, tickets: Set[int], whole: bool }

  var issued: int -> int       // 発券した回数
  var sold: Set[int]
  var jobs: str -> int         // 発券の処理が、いま読んで発券しようとしている券。無ければ0
  var buying: bool             // 21時の前だと判定し、購入を確定していない
  var closed: bool             // 売り終える前日の21時になった。ちょうども含む
  var cancelled: bool
  var list: Set[Roll]          // 本部が作った今日の名簿
  var made: bool               // 中止の後に名簿を作った（検査のためだけに持つ）
  var device: Roll             // 端末の名簿
  var open: bool

  action init = all {
    issued' = Map(1 -> 0, 2 -> 0, 3 -> 0), sold' = OLD, jobs' = JOBS.mapBy(_ => 0), buying' = false, closed' = false, cancelled' = false,
    list' = Set(), made' = false, device' = { day: "yesterday", tickets: Set(1), whole: true }, open' = false,
  }
  action keepSale = all { sold' = sold, buying' = buying, closed' = closed, cancelled' = cancelled }
  action keepList = all { list' = list, made' = made, device' = device, open' = open }

  // 発券の処理。未発券の券を一枚読み、券の行をロックして、まだ発券していないことを確かめて発券する。
  action jobReads(j: str, t: int): bool = all { jobs.get(j) == 0, sold.contains(t), issued.get(t) == 0, not(cancelled), jobs' = jobs.set(j, t), issued' = issued, keepSale, keepList }
  action jobIssues(j: str): bool = all {
    jobs.get(j) != 0, jobs' = jobs.set(j, 0), issued' = if (issued.get(jobs.get(j)) == 0 and not(cancelled)) issued.setBy(jobs.get(j), n => n + 1) else issued, keepSale, keepList,
  }
  action jobStops(j: str): bool = all { jobs.get(j) != 0, jobs' = jobs.set(j, 0), issued' = issued, keepSale, keepList }

  // 買う処理は、イベントの行を共有ロックしたまま、時刻を判定し、購入を確定する。買った券は、まだ発券していない。
  action buyReads = all { not(closed), not(cancelled), not(buying), not(sold.contains(LATE)), buying' = true, sold' = sold, closed' = closed, cancelled' = cancelled, issued' = issued, jobs' = jobs, keepList }
  action buyCommits = all { buying, buying' = false, sold' = sold.union(Set(LATE)), issued' = issued, closed' = closed, cancelled' = cancelled, jobs' = jobs, keepList }
  action close21 = all { not(closed), closed' = true, buying' = buying, sold' = sold, cancelled' = cancelled, issued' = issued, jobs' = jobs, keepList }
  // 中止も、名簿を作る処理も、イベントの行を排他ロックする。買う処理が終わるまで待つ。
  action cancel = all { not(cancelled), not(buying), cancelled' = true, buying' = buying, sold' = sold, closed' = closed, issued' = issued, jobs' = jobs, keepList }
  // 名簿を作る。売り終えた後に、未発券の券が無いことを確かめて、一つだけ作る。
  action makeList = all {
    closed, list == Set(), not(buying), not(cancelled), sold.forall(t => issued.get(t) > 0),
    list' = Set({ day: "today", tickets: sold.filter(t => issued.get(t) > 0), whole: true }), made' = (made or cancelled), device' = device, open' = open, issued' = issued, jobs' = jobs, keepSale,
  }
  // 端末へ渡す。途中で切れると、端末には欠けた名簿が来る。
  action deliver(whole: bool): bool = {
    nondet l = list.oneOf()
    all { not(open), device' = if (whole) l else { day: l.day, tickets: l.tickets.exclude(Set(1)), whole: false }, list' = list, made' = made, open' = open, issued' = issued, jobs' = jobs, keepSale }
  }
  // 入口を開ける。今日の日付で、内容のハッシュ値が合う名簿だけで開ける。
  action openGate = all { not(open), device.day == "today", device.whole, open' = true, device' = device, list' = list, made' = made, issued' = issued, jobs' = jobs, keepSale }
  action stutter = all { issued' = issued, jobs' = jobs, keepSale, keepList }
  action step = {
    nondet j = JOBS.oneOf()
    nondet t = Set(1, 2, 3).oneOf()
    any { jobReads(j, t), jobIssues(j), jobStops(j), buyReads, buyCommits, close21, cancel, makeList, deliver(true), deliver(false), openGate, stutter }
  }

  val issuedOnce = Set(1, 2, 3).forall(t => issued.get(t) <= 1)
  val nobodyMissing = (open and not(cancelled)) implies sold.subseteq(device.tickets)
  val onlyTodaysList = open implies device.day == "today" and device.whole
  val noListAfterCancel = not(made)

  // 起動し直される限り、いつか、中止になるか、売れていた券をすべて発券し終える。止まることが永久に続くなら、終わらない。
  action jobGoes = { nondet j = JOBS.oneOf() jobIssues(j) }
  action jobStarts = { nondet j = JOBS.oneOf() nondet t = OLD.oneOf() jobReads(j, t) }
  temporal finishes = (strongFair(jobGoes, issued) and weakFair(jobStarts, jobs)) implies eventually(cancelled or OLD.forall(t => issued.get(t) > 0))
  temporal finishesWithoutRestart = strongFair(jobGoes, issued) implies eventually(cancelled or OLD.forall(t => issued.get(t) > 0))

  action issue(j: str, t: int): bool = jobReads(j, t).then(jobIssues(j))
  // 正常に終わった例：21時の前にもう一枚売り、三枚を発券し、名簿を作って開ける。
  run ordinaryMorningTest = init.then(buyReads).then(buyCommits).then(close21).then(issue("x", 1)).then(issue("x", 2)).then(issue("x", 3)).then(makeList).then(deliver(true)).then(openGate).expect(device.tickets == Set(1, 2, 3))
  // 場面に届いた例：二つの処理が、同じ券を読む。発券は一度である。
  run bothReadSameTest = init.then(jobReads("x", 1)).then(jobReads("y", 1)).then(jobIssues("x")).then(jobIssues("y")).expect(issued.get(1) == 1)
  // 場面に届いた例：途中で止まり、起動し直して、残りを続ける。
  run stoppedThenRestartedTest = init.then(issue("x", 1)).then(jobReads("x", 2)).then(jobStops("x")).then(close21).then(makeList).fail()
  // 場面に届いた例：21時の前だと判定した購入が、21時を過ぎてから確定する。名簿は、それを待ち、その券を発券してから作る。
  run boughtAcross21Test = init.then(issue("x", 1)).then(issue("x", 2)).then(buyReads).then(close21).then(buyCommits).then(makeList).fail()
  // 場面に届いた例：渡す途中で切れた名簿では開かない。配り直すと開く。
  run cutThenAgainTest = init.then(issue("x", 1)).then(issue("x", 2)).then(close21).then(makeList).then(deliver(false)).then(openGate).fail()
}
