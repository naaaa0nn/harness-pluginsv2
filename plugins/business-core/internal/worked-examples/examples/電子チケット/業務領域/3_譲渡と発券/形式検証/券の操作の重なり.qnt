// 券の状態を読んでから確定するまでの間に、別の操作が先に確定しても、発券した券の持ち主が変わらず、出していない券が移らないか（直した後）。
// 確かめる決まりと、性質の名前：
//   BDD-TICKET-ISSUING-006（永続化「券の譲渡を申し出ていること」が変わったら拒む）          issuedIsFinal、movesOnlyWhenOffered
//   BDD-TICKET-ISSUING-012（永続化「券を、見た値段でリセールに出していること」が変わったら拒む）  movesOnlyWhenOffered、paysShownPrice
//   BDD-TICKET-ISSUING-016（同じ行。見た値段が変わったら拒む）                               paysShownPrice
//   BDD-TICKET-ISSUING-013（永続化「求めた人が券の持ち主であること」が変わったら拒む）        onlyHolderDecides
//   BDD-TICKET-ISSUING-014、015、038（永続化「取り下げようとした申し出や出品が続いていること」が変わったら拒む）  takesBackOnlyTarget
//   BDD-TICKET-ISSUING-024（永続化「券の譲渡を申し出ていること」が変わったら、断ることも拒む）  takesBackOnlyTarget
//   BDD-TICKET-ISSUING-019、有効期間（業務知識）                                          movesBeforeDeadline
//   BDD-TICKET-ISSUING-027（永続化「券を戻す時に、期限の21時より前であること」）              movesBeforeDeadline
//   状態不変条件1「一つの券の持ち主は、いつも一人である」（業務知識）                      movesOnlyWhenOffered、onlyHolderDecides
//   状態不変条件2「発券した券の持ち主は、変わらない」（業務知識）                          issuedIsFinal
//   遷移制約（業務知識）                                                                neverSkips
//
// どの操作も、読んで判定する一歩（read）と、確定する一歩（commit）に分ける。間に、もう一つの操作が、読むことも確定することも何度でもできる。
// 確定する時に、同じ条件をもう一度確かめ、成り立たなければ拒む。
// 確かめる条件は、永続化の「満たすべき条件」にあるとおりである。一つずつ外した形は「券の操作の重なり_直す前.qnt」にある。
// 捨てたもの：異議の一件ごとの見分け（同じ取り上げへの答えは一度だけであることは、永続化の `withdrawal_appeals` の行で決まる）と、代金で償うこと。拒んだ時に示す理由と、いまの値段。券は一枚、人は三人、値段は二通り。値段の上限、発券の始まりの日時、中の権利、受け取る人の枚数の上限は写さない。枚数の上限は、業務連携の「一人が持てる枚数.qnt」で調べる。同時に進む操作は二つまでである。
//
//   issuedIsFinal         発券した券は、載せた名の人がいまも持ち主で、譲渡にもリセールにも出ておらず、取り上げられてもいない
//   movesOnlyWhenOffered  券が移るのは、その時の持ち主が、その人に申し出ているか、リセールに出している時だけである
//   paysShownPrice        買った人が払う額は、確定した時に出ていた値段である
//   onlyHolderDecides     出す、取り下げる、発券するのは、確定した時の持ち主だけで、もう別の人のものになった券は取り上げない
//   takesBackOnlyTarget   取り下げと、断ることが成立するのは、対象の申し出や出品が、確定した時にもある時だけである
//   movesBeforeDeadline   期限の21時を過ぎたら、発券の処理が済んでいなくても、券は移らず、出されず、戻されもしない
//   neverSkips            譲渡の申し出とリセールの間を直に移らず、発券した後は動かず、取り上げた後は発券の前へ戻るだけである
//
//   quint verify "券の操作の重なり.qnt" --backend=tlc --invariants issuedIsFinal movesOnlyWhenOffered paysShownPrice onlyHolderDecides takesBackOnlyTarget movesBeforeDeadline neverSkips → 違反なし
//   quint test "券の操作の重なり.qnt"                                                      → 前件に届く例
module ticket_overlap {
  pure val PEOPLE: Set[str] = Set("a", "b", "c")
  pure val PRICES: Set[int] = Set(1, 2)
  pure val SLOTS: Set[str] = Set("x", "y")
  type Row = { holder: str, recipient: str, price: int, ending: str, late: bool }   // 相手が "" で値段が 0 なら、offers の行は無い。late は、期限の21時を過ぎたことである
  type Request = { op: str, who: str, to: str, price: int }
  pure val IDLE: Request = { op: "none", who: "", to: "", price: 0 }
  // 求めの一覧。持ち主がする操作の who は、読んだ時の持ち主である。取り上げと、券を戻すことの who は、不正な出品をしたとされた人である。
  pure val REQUESTS: Set[Request] = Set(
    Set("take", "decline", "issue", "withdraw", "restore").map(o => PEOPLE.map(p => { op: o, who: p, to: "", price: 0 })).flatten(),
    Set("buy", "sell").map(o => tuples(PEOPLE, PRICES).map(((p, n)) => { op: o, who: p, to: "", price: n })).flatten(),
    tuples(PEOPLE, PEOPLE).filter(((p, t)) => p != t).map(((p, t)) => { op: "give", who: p, to: t, price: 0 }),
    // 取り下げは、対象の申し出（相手）か出品（値段）を持つ。
    tuples(PEOPLE, PEOPLE).filter(((p, t)) => p != t).map(((p, t)) => { op: "takeBack", who: p, to: t, price: 0 }),
    tuples(PEOPLE, PRICES).map(((p, n)) => { op: "takeBack", who: p, to: "", price: n }),
    Set({ op: "deadline", who: "", to: "", price: 0 })
  ).flatten()

  var row: Row
  var reading: str -> Request   // 事実を読んで「できる」と判定し、まだ確定していない操作。無ければ IDLE
  // 取り下げか、断ることを読んだ後に、その対象の申し出や出品が終わった処理。申し出と出品の番号が変わったことに当たる。
  var ended: Set[str]
  var issuedTo: str             // 発券した券に載せた名。発券していなければ ""
  var was: str                  // 一つ前の券の状態
  var movedUnoffered: bool      // 券が移った時に、持ち主は、その人に渡すとも、リセールに出すともしていなかった
  var paidOther: bool           // 買った人が払った額が、その時に出ていた値段と違った
  var strangerActed: bool       // もう持ち主でない人の求めで、出す、取り下げる、発券する、取り上げるのどれかが起きた
  var tookBackOther: bool       // 取り下げか、断ることが成立した時に、対象の申し出や出品は、もう無かった
  var movedLate: bool           // 期限の21時を過ぎた後に、券が移ったか、出されたか、戻された

  pure def noOffer(r: Row): bool = r.recipient == "" and r.price == 0
  pure def stateOf(r: Row): str =
    if (r.ending != "") r.ending else if (r.recipient != "") "giving" else if (r.price != 0) "selling" else "before"
  // 取り下げの対象の申し出か出品が、いまもある。断るときは、自分を相手とする申し出である。
  pure def hasTarget(q: Request, r: Row): bool =
    if (q.op == "decline") r.recipient == q.who else not(noOffer(r)) and r.recipient == q.to and r.price == q.price
  // その操作ができるか。業務知識の事前条件と、永続化の「満たすべき条件」である。
  pure def allowed(q: Request, r: Row): bool = {
    val mine = q.who == r.holder
    if (q.op == "take") r.ending == "" and not(r.late) and r.recipient == q.who
    else if (q.op == "decline") r.ending == "" and hasTarget(q, r)
    else if (q.op == "buy") r.ending == "" and not(r.late) and r.price == q.price and not(mine)
    else if (q.op == "takeBack") r.ending == "" and hasTarget(q, r) and mine
    else if (q.op == "deadline") r.ending == "" and r.late
    else if (q.op == "withdraw") r.ending == "" and mine
    else if (q.op == "restore") r.ending == "withdrawn" and not(r.late) and mine
    else r.ending == "" and noOffer(r) and mine and (q.op == "issue" or not(r.late))    // give、sell、issue
  }
  pure def result(q: Request, r: Row): Row = {
    val cleared = r.with("recipient", "").with("price", 0)
    if (q.op == "take" or q.op == "buy") cleared.with("holder", q.who)
    else if (q.op == "give") cleared.with("recipient", q.to)
    else if (q.op == "sell") cleared.with("price", q.price)
    else if (q.op == "takeBack" or q.op == "decline") cleared
    else if (q.op == "withdraw") cleared.with("ending", "withdrawn")
    else if (q.op == "restore") cleared.with("ending", "")
    else if (q.op == "deadline") cleared.with("ending", "issued")
    else r.with("ending", "issued")
  }

  action init = all {
    row' = { holder: "a", recipient: "", price: 0, ending: "", late: false }, reading' = SLOTS.mapBy(_ => IDLE), issuedTo' = "", was' = "before",
    movedUnoffered' = false, paidOther' = false, strangerActed' = false, tookBackOther' = false, movedLate' = false, ended' = Set(),
  }
  action keepRow = all {
    row' = row, issuedTo' = issuedTo, was' = stateOf(row), movedUnoffered' = movedUnoffered, paidOther' = paidOther, strangerActed' = strangerActed,
    tookBackOther' = tookBackOther, movedLate' = movedLate,
  }
  // 読む一歩。できると判定し、求めた人、相手、見た値段を手元に持つ。
  action read(s: str, q: Request): bool = all { reading.get(s) == IDLE, allowed(q, row), reading' = reading.set(s, q), ended' = ended, keepRow }
  // 期限の21時を過ぎる。窓口係が発券を終えるまでは、券は「発券の前」のことがある。
  action passDeadline = all {
    not(row.late), row' = row.with("late", true), ended' = ended, reading' = reading, issuedTo' = issuedTo, was' = stateOf(row), movedUnoffered' = movedUnoffered,
    paidOther' = paidOther, strangerActed' = strangerActed, tookBackOther' = tookBackOther, movedLate' = movedLate,
  }
  // 途中で止まる。何も確定しない。
  action stop(s: str): bool = all { reading.get(s) != IDLE, reading' = reading.set(s, IDLE), ended' = ended.exclude(Set(s)), keepRow }
  // 確定する一歩。確定の時点の行で判定し直し、成り立たなければ拒む。
  action commit(s: str): bool = {
    val q = reading.get(s)
    val ok = allowed(q, row) and not(ended.contains(s))
    all {
      q != IDLE, reading' = reading.set(s, IDLE), ended' = ended.union(if (ok and not(noOffer(row))) SLOTS.filter(x => Set("takeBack", "decline").contains(reading.get(x).op)) else Set()).exclude(Set(s)), was' = stateOf(row),
      row' = if (ok) result(q, row) else row,
      issuedTo' = if (ok and q.op == "issue") q.who else if (ok and q.op == "deadline") row.holder else issuedTo,
      movedUnoffered' = (movedUnoffered or (ok and ((q.op == "take" and row.recipient != q.who) or (q.op == "buy" and row.price == 0)))),
      paidOther' = (paidOther or (ok and q.op == "buy" and row.price != q.price)),
      strangerActed' = (strangerActed or (ok and Set("give", "sell", "takeBack", "issue", "withdraw").contains(q.op) and row.holder != q.who)),
      tookBackOther' = (tookBackOther or (ok and Set("takeBack", "decline").contains(q.op) and (ended.contains(s) or not(hasTarget(q, row))))),
      movedLate' = (movedLate or (ok and row.late and Set("take", "buy", "give", "sell", "restore").contains(q.op))),
    }
  }
  action step = {
    nondet s = SLOTS.oneOf()
    any { { nondet q = REQUESTS.filter(x => allowed(x, row)).oneOf() read(s, q) }, commit(s), stop(s), passDeadline }
  }

  val issuedIsFinal = issuedTo != "" implies row.ending == "issued" and row.holder == issuedTo and noOffer(row)
  val movesOnlyWhenOffered = not(movedUnoffered)
  val paysShownPrice = not(paidOther)
  val onlyHolderDecides = not(strangerActed)
  val takesBackOnlyTarget = not(tookBackOther)
  val movesBeforeDeadline = not(movedLate)
  val neverSkips = {
    val now = stateOf(row)
    not(was == "giving" and now == "selling") and not(was == "selling" and now == "giving")
      and (was == "issued" implies now == "issued") and (was == "withdrawn" implies Set("withdrawn", "before").contains(now))
  }

  // 前件に届く例
  pure def ask(o: str, p: str): Request = { op: o, who: p, to: "", price: 0 }
  pure def giveTo(p: str, t: str): Request = { op: "give", who: p, to: t, price: 0 }
  pure def at(o: str, p: str, n: int): Request = { op: o, who: p, to: "", price: n }
  pure def back(p: str, t: str, n: int): Request = { op: "takeBack", who: p, to: t, price: n }
  pure val DEADLINE: Request = ask("deadline", "")
  action now(q: Request): bool = read("y", q).then(commit("y"))
  action deadlineIssues: bool = passDeadline.then(now(DEADLINE))
  // BDD-TICKET-ISSUING-006：受け取りが読んだ後に、期限の発券が先に確定する。受け取りは拒まれ、持ち主は a のままである。
  run deadlineBeforeTakeTest =
    init.then(now(giveTo("a", "b"))).then(read("x", ask("take", "b"))).then(deadlineIssues).expect(row.ending == "issued" and reading.get("x") != IDLE)
      .then(commit("x")).expect(row.holder == "a" and issuedTo == "a" and reading.get("x") == IDLE)
  // 順が逆なら、受け取った b の名で発券する。
  run takeBeforeDeadlineTest =
    init.then(now(giveTo("a", "b"))).then(now(ask("take", "b"))).then(deadlineIssues).expect(row.holder == "b" and issuedTo == "b")
  // BDD-TICKET-ISSUING-012：買う人が読んだ後に、取り下げて譲渡へ替える。買うことは拒まれ、b に申し出たままである。
  run changedToGivingBeforeBuyTest =
    init.then(now(at("sell", "a", 2))).then(read("x", at("buy", "c", 2))).then(now(back("a", "", 2))).then(now(giveTo("a", "b")))
      .then(commit("x")).expect(row.holder == "a" and row.recipient == "b")
  // BDD-TICKET-ISSUING-016：買う人が読んだ後に、取り下げて安い値段で出し直す。見た値段では買えず、出し直した値段で出たままである。
  run priceChangedBeforeBuyTest =
    init.then(now(at("sell", "a", 2))).then(read("x", at("buy", "c", 2))).then(now(back("a", "", 2))).then(now(at("sell", "a", 1)))
      .then(commit("x")).expect(row.holder == "a" and row.price == 1)
  // 二人が同じ値段を読む。先に確定した一人だけが買える。
  run twoBuyersTest =
    init.then(now(at("sell", "a", 1))).then(read("x", at("buy", "c", 1))).then(now(at("buy", "b", 1))).then(commit("x")).expect(row.holder == "b")
  // 途中で止まった後に、もう一度受け取れる。
  run retryAfterStopTest =
    init.then(now(giveTo("a", "b"))).then(read("x", ask("take", "b"))).then(stop("x")).expect(row.holder == "a" and row.recipient == "b")
      .then(now(ask("take", "b"))).expect(row.holder == "b")
  // a が別の求めを読んだ後に、券が b のものになる。a の求めは拒まれる。
  run formerHolderTest =
    init.then(read("x", giveTo("a", "c"))).then(now(giveTo("a", "b"))).then(now(ask("take", "b"))).then(commit("x")).expect(row.holder == "b" and noOffer(row))
  // BDD-TICKET-ISSUING-013：a が発券を読んだ後に、b が受け取る。a の発券は拒まれ、発券されない。
  run formerHolderIssueTest =
    init.then(read("x", ask("issue", "a"))).then(now(giveTo("a", "b"))).then(now(ask("take", "b"))).then(commit("x"))
      .expect(row.holder == "b" and row.ending == "" and issuedTo == "")
  // 重なりが無ければ、取り下げて、発券の前に戻る。
  run takeBackTest = init.then(now(at("sell", "a", 2))).then(now(back("a", "", 2))).expect(stateOf(row) == "before" and row.holder == "a")
  // BDD-TICKET-ISSUING-014：出品の取り下げを読んだ後に、期限の発券が先に確定する。取り下げは成立しない。
  run deadlineBeforeTakeBackTest =
    init.then(now(at("sell", "a", 2))).then(read("x", back("a", "", 2))).then(deadlineIssues).then(commit("x"))
      .expect(row.ending == "issued" and row.holder == "a" and issuedTo == "a" and not(tookBackOther) and reading.get("x") == IDLE)
  // BDD-TICKET-ISSUING-015：申し出の取り下げを読んだ後に、取り上げが先に確定する。取り下げは成立しない。
  run withdrawBeforeTakeBackTest =
    init.then(now(giveTo("a", "b"))).then(read("x", back("a", "b", 0))).then(now(ask("withdraw", "a"))).then(commit("x"))
      .expect(row.ending == "withdrawn" and not(tookBackOther) and reading.get("x") == IDLE)
  // BDD-TICKET-ISSUING-024：断ることを読んだ後に、取り下げて、リセールに出し直す。断る求めは、その出品を終わらせない。
  run takenBackBeforeDeclineTest =
    init.then(now(giveTo("a", "b"))).then(read("x", ask("decline", "b"))).then(now(back("a", "b", 0))).then(now(at("sell", "a", 2)))
      .then(commit("x")).expect(row.price == 2 and row.holder == "a" and not(tookBackOther))
  // BDD-TICKET-ISSUING-017：断ると、券は元の持ち主のもので、別の人に申し出られる。
  run declineTest =
    init.then(now(giveTo("a", "b"))).then(now(ask("decline", "b"))).expect(stateOf(row) == "before" and row.holder == "a")
      .then(now(giveTo("a", "c"))).expect(row.recipient == "c")
  // BDD-TICKET-ISSUING-019：受け取りを読んだ後に21時を過ぎる。まだ発券していなくても、受け取れない。リセールに出すこともできない。
  run lateTakeTest =
    init.then(now(giveTo("a", "b"))).then(read("x", ask("take", "b"))).then(passDeadline).then(commit("x"))
      .expect(row.holder == "a" and row.ending == "" and row.recipient == "b")
  run lateSellTest = init.then(passDeadline).then(read("x", at("sell", "a", 1))).fail()
  // BDD-TICKET-ISSUING-025：21時より前なら、戻して、また譲れる。
  run restoreTest =
    init.then(now(ask("withdraw", "a"))).then(now(ask("restore", "a"))).expect(stateOf(row) == "before" and row.holder == "a")
      .then(now(giveTo("a", "b"))).then(now(ask("take", "b"))).expect(row.holder == "b")
  // BDD-TICKET-ISSUING-027：戻せると読んだ後に21時を過ぎると、取り上げたままである。期限の発券もされない。
  run lateRestoreTest =
    init.then(now(ask("withdraw", "a"))).then(read("x", ask("restore", "a"))).then(passDeadline).then(commit("x"))
      .expect(row.ending == "withdrawn" and issuedTo == "").then(read("x", DEADLINE)).fail()
  // 取り下げを読んだ後に、別の相手へ申し出直す。前の申し出の取り下げは、新しい申し出を消さない。
  run reofferedBeforeTakeBackTest =
    init.then(now(giveTo("a", "b"))).then(read("x", back("a", "b", 0))).then(now(back("a", "b", 0))).then(now(giveTo("a", "c")))
      .then(commit("x")).expect(row.recipient == "c")
  // BDD-TICKET-ISSUING-038：取り下げを読んだ後に断られ、同じ相手へ申し出直す。前の取り下げは、新しい申し出を消さない。
  run sameRecipientAgainTest =
    init.then(now(giveTo("a", "b"))).then(read("x", back("a", "b", 0))).then(now(ask("decline", "b"))).then(now(giveTo("a", "b")))
      .then(commit("x")).expect(row.recipient == "b" and not(tookBackOther))
}
