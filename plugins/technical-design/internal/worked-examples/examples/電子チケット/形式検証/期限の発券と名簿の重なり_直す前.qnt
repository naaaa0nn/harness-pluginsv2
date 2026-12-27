// 設計の参照先 [販売終了から名簿配布まで](../全体.md#販売終了から名簿配布まで)。
// 期限の発券と名簿の重なり.qnt の手順を、一つずつ変える。w が、変えた手順の名前である。asAgreed は、今の設計と同じに動く。
// 状態と性質の意味は、期限の発券と名簿の重なり.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module issue_and_list_before {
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
  action jobIssues(w: str, j: str): bool = all {
    jobs.get(j) != 0, jobs' = jobs.set(j, 0), issued' = if ((issued.get(jobs.get(j)) == 0 or w == "issueAsRead") and not(cancelled)) issued.setBy(jobs.get(j), n => n + 1) else issued, keepSale, keepList,
  }
  action jobStops(j: str): bool = all { jobs.get(j) != 0, jobs' = jobs.set(j, 0), issued' = issued, keepSale, keepList }

  // 買う処理は、イベントの行を共有ロックしたまま、時刻を判定し、購入を確定する。買った券は、まだ発券していない。
  action buyReads = all { not(closed), not(cancelled), not(buying), not(sold.contains(LATE)), buying' = true, sold' = sold, closed' = closed, cancelled' = cancelled, issued' = issued, jobs' = jobs, keepList }
  action buyCommits = all { buying, buying' = false, sold' = sold.union(Set(LATE)), issued' = issued, closed' = closed, cancelled' = cancelled, jobs' = jobs, keepList }
  action close21 = all { not(closed), closed' = true, buying' = buying, sold' = sold, cancelled' = cancelled, issued' = issued, jobs' = jobs, keepList }
  // 中止も、名簿を作る処理も、イベントの行を排他ロックする。買う処理が終わるまで待つ。
  action cancel = all { not(cancelled), not(buying), cancelled' = true, buying' = buying, sold' = sold, closed' = closed, issued' = issued, jobs' = jobs, keepList }
  // 名簿を作る。売り終えた後に、未発券の券が無いことを確かめて、一つだけ作る。
  action makeList(w: str): bool = all {
    closed or w == "beforeClose", list == Set(), not(buying) or w == "listNoWait", not(cancelled) or w == "listAfterCancel", sold.forall(t => issued.get(t) > 0) or w == "listUnissued",
    list' = Set({ day: "today", tickets: sold.filter(t => issued.get(t) > 0), whole: true }), made' = (made or cancelled), device' = device, open' = open, issued' = issued, jobs' = jobs, keepSale,
  }
  // 端末へ渡す。途中で切れると、端末には欠けた名簿が来る。
  action deliver(whole: bool): bool = {
    nondet l = list.oneOf()
    all { not(open), device' = if (whole) l else { day: l.day, tickets: l.tickets.exclude(Set(1)), whole: false }, list' = list, made' = made, open' = open, issued' = issued, jobs' = jobs, keepSale }
  }
  // 入口を開ける。今日の日付で、内容のハッシュ値が合う名簿だけで開ける。
  action openGate(w: str): bool = all { not(open), device.day == "today" or w == "dateUnchecked", device.whole or w == "hashUnchecked", open' = true, device' = device, list' = list, made' = made, issued' = issued, jobs' = jobs, keepSale }
  action stutter = all { issued' = issued, jobs' = jobs, keepSale, keepList }
  action plan(w: str): bool = {
    nondet j = JOBS.oneOf()
    nondet t = Set(1, 2, 3).oneOf()
    any { jobReads(j, t), jobIssues(w, j), jobStops(j), buyReads, buyCommits, close21, cancel, makeList(w), deliver(true), deliver(false), openGate(w), stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")              // 手順を変えない。どの性質も通る
  action stepIssueAsRead = plan("issueAsRead")        // 発券する時に、まだ発券していないかを確かめ直さない
  action stepListUnissued = plan("listUnissued")      // 未発券の券が残っていても、名簿を作る
  action stepBeforeClose = plan("beforeClose")        // 売り終える前に、名簿を作る
  action stepListNoWait = plan("listNoWait")          // 確定していない購入を待たずに、名簿を作る
  action stepListAfterCancel = plan("listAfterCancel") // 中止にした日の名簿も作る
  action stepDateUnchecked = plan("dateUnchecked")    // 名簿の日付を見ずに、入口を開ける
  action stepHashUnchecked = plan("hashUnchecked")    // 名簿の内容が欠けていないかを見ずに、入口を開ける

  val issuedOnce = Set(1, 2, 3).forall(t => issued.get(t) <= 1)
  val nobodyMissing = (open and not(cancelled)) implies sold.subseteq(device.tickets)
  val onlyTodaysList = open implies device.day == "today" and device.whole
  val noListAfterCancel = not(made)
}
