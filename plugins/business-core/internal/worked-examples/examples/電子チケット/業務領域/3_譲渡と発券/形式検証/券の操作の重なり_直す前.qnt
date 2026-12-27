// 券の状態を読んでから確定するまでの間に、別の操作が先に確定しても、発券した券の持ち主が変わらず、出していない券が移らないか（直す前）。
// 行、操作、数、捨てたもの、性質の意味は「券の操作の重なり.qnt」と同じである。確定の仕方だけが違う案を並べる。案1から案5と案19、案20、案22は、読んだ時の判定のまま確定するか、一緒に消す行を消さない形である。案6は、求めた人がいまも持ち主かを、どの操作でも確かめない形である。
// 案7から案18と、案21は、確定の時点で確かめる条件を、一つだけ外した形である。
// 無作為の実行（quint run）では出にくい違反は、すべての状態を調べる命令（quint verify）で出す。
//
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepTakeAsRead --invariants issuedIsFinal
//     → 違反。BDD-TICKET-ISSUING-006。受け取りを読んだ時の判定のまま確定すると、発券した後に持ち主が替わり、券の名と食い違う。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepTakeAsRead --invariants movesOnlyWhenOffered
//     → 違反。取り下げた後でも、読んだ時の申し出で券が移る。
//   quint run "券の操作の重なり_直す前.qnt" --step=stepBuyAsRead --invariant=movesOnlyWhenOffered
//     → 違反。BDD-TICKET-ISSUING-012。買うことを読んだ時の判定のまま確定すると、譲渡に替えた券や、取り下げた券が売れる。
//   quint run "券の操作の重なり_直す前.qnt" --step=stepBuyAsRead --invariant=paysShownPrice
//     → 違反。BDD-TICKET-ISSUING-012。読んだ後に値段が変わると、出ている値段と違う額で買える。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepOfferAsRead --invariants issuedIsFinal
//     → 違反。出すことを読んだ時の判定のまま上書きすると、発券した券が譲渡かリセールに出る。
//   quint run "券の操作の重なり_直す前.qnt" --step=stepOfferAsRead --invariant=neverSkips
//     → 違反。遷移制約。二つの求めが重なると、取り下げずに譲渡とリセールの間を移る。
//   quint run "券の操作の重なり_直す前.qnt" --step=stepIssueAsRead --invariant=issuedIsFinal
//     → 違反。発券を読んだ時の判定のまま確定すると、譲渡やリセールに出したままの券や、別の人のものになった券を発券する。
//   quint run "券の操作の重なり_直す前.qnt" --step=stepDeadlineKeepsOffer --invariant=issuedIsFinal
//     → 違反。期限の発券で、申し出の行を一緒に消さないと、発券した券が譲渡かリセールに出たまま残る。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepHolderUnchecked --invariants onlyHolderDecides
//     → 違反。求めた人がいまも持ち主かを確かめず、券の行だけを確かめると、前の持ち主の求めで、いまの持ち主の券が出され、取り下げられ、発券される。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepTakeAnyone --invariants movesOnlyWhenOffered
//     → 違反。相手を決めた申し出かを確かめず、申し出があることだけを確かめると、決めた相手でない人が受け取る。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepBuyAnyPrice --invariants paysShownPrice
//     → 違反。リセールに出ていることだけを確かめ、値段を確かめないと、出ている値段と違う額で買える。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepOfferAfterEnd --invariants issuedIsFinal
//     → 違反。出す時に、発券していないことだけを確かめないと、発券した券が譲渡かリセールに出る。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepOfferOverOffer --invariants neverSkips
//     → 違反。遷移制約。出す時に、ほかの申し出が無いことだけを確かめないと、取り下げずに譲渡とリセールの間を移る。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepIssueOverOffer --invariants issuedIsFinal
//     → 違反。発券する時に、申し出が無いことだけを確かめないと、発券した券が譲渡かリセールに出たまま残る。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepDeadlineAfterEnd --invariants neverSkips
//     → 違反。遷移制約。期限の発券が、取り上げた券かを確かめずに上書きすると、取り上げた券が発券した券になる。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepWithdrawAfterEnd --invariants neverSkips
//     → 違反。遷移制約。取り上げが、発券した券かを確かめずに上書きすると、発券した券が取り上げられる。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepGiveByFormer --invariants onlyHolderDecides
//     → 違反。出す時に、求めた人がいまも持ち主かだけを確かめないと、前の持ち主が、いまの持ち主の券を出す。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepTakeBackByFormer --invariants onlyHolderDecides
//     → 違反。取り下げる時に、同じことだけを確かめないと、前の持ち主が、いまの持ち主の申し出を取り下げる。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepIssueByFormer --invariants onlyHolderDecides
//     → 違反。発券する時に、同じことだけを確かめないと、前の持ち主の求めで、いまの持ち主の券が発券される。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepWithdrawFromNext --invariants onlyHolderDecides
//     → 違反。取り上げる時に、不正な出品をした人のままかだけを確かめないと、もう別の人のものになった券を取り上げる。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepTakeBackAnyOffer --invariants takesBackOnlyTarget
//     → 違反。取り下げる時に、対象の申し出や出品のままかだけを確かめないと、申し出直した別の相手への申し出を消す。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepTakeBackAsRead --invariants takesBackOnlyTarget
//     → 違反。BDD-TICKET-ISSUING-014、015。取り下げを読んだ時の判定のまま確定すると、発券した券や取り上げた券について、取り下げたと答える。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepDeclineAsRead --invariants takesBackOnlyTarget
//     → 違反。BDD-TICKET-ISSUING-024。断ることを読んだ時の判定のまま確定すると、取り下げた後に出し直したリセールや、別の相手への申し出が終わる。
//   quint run "券の操作の重なり_直す前.qnt" --step=stepLateUnchecked --invariant=movesBeforeDeadline
//     → 違反。BDD-TICKET-ISSUING-019。発券したかだけを確かめ、時刻を確かめないと、21時を過ぎても、発券の順番が来ていない券だけが譲れる。
//   quint verify "券の操作の重なり_直す前.qnt" --backend=tlc --step=stepRestoreAsRead --invariants movesBeforeDeadline
//     → 違反。BDD-TICKET-ISSUING-027。券を戻すことを読んだ時の判定のまま確定すると、21時を過ぎて、もう譲れない券が戻る。
module ticket_overlap_before {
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
  pure def result(plan: str, q: Request, r: Row): Row = {
    val cleared = r.with("recipient", "").with("price", 0)
    if (q.op == "take" or q.op == "buy") cleared.with("holder", q.who)
    else if (q.op == "give") cleared.with("recipient", q.to)
    else if (q.op == "sell") cleared.with("price", q.price)
    else if (q.op == "takeBack" or q.op == "decline") cleared
    else if (q.op == "withdraw") cleared.with("ending", "withdrawn")
    else if (q.op == "restore") cleared.with("ending", "")
    else if (q.op == "deadline") (if (plan == "deadlineKeepsOffer") r else cleared).with("ending", "issued")
    else r.with("ending", "issued")
  }

  action init = all {
    row' = { holder: "a", recipient: "", price: 0, ending: "", late: false }, reading' = SLOTS.mapBy(_ => IDLE), issuedTo' = "", was' = "before",
    movedUnoffered' = false, paidOther' = false, strangerActed' = false, tookBackOther' = false, movedLate' = false,
  }
  action keepRow = all {
    row' = row, issuedTo' = issuedTo, was' = stateOf(row), movedUnoffered' = movedUnoffered, paidOther' = paidOther, strangerActed' = strangerActed,
    tookBackOther' = tookBackOther, movedLate' = movedLate,
  }
  // 読む一歩。できると判定し、求めた人、相手、見た値段を手元に持つ。
  action read(s: str, q: Request): bool = all { reading.get(s) == IDLE, allowed(q, row), reading' = reading.set(s, q), keepRow }
  // 期限の21時を過ぎる。窓口係が発券を終えるまでは、券は「発券の前」のことがある。
  action passDeadline = all {
    not(row.late), row' = row.with("late", true), reading' = reading, issuedTo' = issuedTo, was' = stateOf(row), movedUnoffered' = movedUnoffered,
    paidOther' = paidOther, strangerActed' = strangerActed, tookBackOther' = tookBackOther, movedLate' = movedLate,
  }
  // 途中で止まる。何も確定しない。
  action stop(s: str): bool = all { reading.get(s) != IDLE, reading' = reading.set(s, IDLE), keepRow }
  // 案ごとに、読んだ時の判定のまま確定する操作。発券と取り上げの行は、一枚の券に一つしか足せない。
  pure def asRead(plan: str, q: Request, r: Row): bool = or {
    plan == "takeAsRead" and q.op == "take",
    plan == "buyAsRead" and q.op == "buy",
    plan == "offerAsRead" and Set("give", "sell").contains(q.op),
    plan == "issueAsRead" and q.op == "issue" and r.ending == "",
    // 条件を一つだけ外す。
    plan == "takeAnyone" and q.op == "take" and not(r.late) and r.ending == "" and r.recipient != "",
    plan == "buyAnyPrice" and q.op == "buy" and not(r.late) and r.ending == "" and r.price != 0 and q.who != r.holder,
    plan == "offerAfterEnd" and not(r.late) and Set("give", "sell").contains(q.op) and noOffer(r) and q.who == r.holder,
    plan == "offerOverOffer" and not(r.late) and Set("give", "sell").contains(q.op) and r.ending == "" and q.who == r.holder,
    plan == "issueOverOffer" and q.op == "issue" and r.ending == "" and q.who == r.holder,
    plan == "deadlineAfterEnd" and q.op == "deadline",
    plan == "withdrawAfterEnd" and q.op == "withdraw" and q.who == r.holder,
    plan == "giveByFormer" and not(r.late) and Set("give", "sell").contains(q.op) and r.ending == "" and noOffer(r),
    plan == "takeBackByFormer" and q.op == "takeBack" and r.ending == "" and hasTarget(q, r),
    plan == "takeBackAnyOffer" and q.op == "takeBack" and r.ending == "" and not(noOffer(r)) and q.who == r.holder,
    plan == "takeBackAsRead" and q.op == "takeBack",
    plan == "declineAsRead" and q.op == "decline",
    plan == "restoreAsRead" and q.op == "restore",
    plan == "lateUnchecked" and allowed(q, r.with("late", false)),
    plan == "issueByFormer" and q.op == "issue" and r.ending == "" and noOffer(r),
    plan == "withdrawFromNext" and q.op == "withdraw" and r.ending == "",
    // 券の行だけを確かめ、求めた人がいまも持ち主かを確かめない。
    plan == "holderUnchecked" and Set("give", "sell", "takeBack", "issue", "withdraw").contains(q.op) and allowed(q.with("who", r.holder), r),
  }
  action commit(plan: str, s: str): bool = {
    val q = reading.get(s)
    val ok = q != IDLE and (allowed(q, row) or asRead(plan, q, row))
    all {
      q != IDLE, reading' = reading.set(s, IDLE), was' = stateOf(row),
      row' = if (ok) result(plan, q, row) else row,
      issuedTo' = if (ok and q.op == "issue" and plan != "holderUnchecked") q.who else if (ok and Set("issue", "deadline").contains(q.op)) row.holder else issuedTo,
      movedUnoffered' = (movedUnoffered or (ok and ((q.op == "take" and row.recipient != q.who) or (q.op == "buy" and row.price == 0)))),
      paidOther' = (paidOther or (ok and q.op == "buy" and row.price != q.price)),
      strangerActed' = (strangerActed or (ok and Set("give", "sell", "takeBack", "issue", "withdraw").contains(q.op) and row.holder != q.who)),
      tookBackOther' = (tookBackOther or (ok and Set("takeBack", "decline").contains(q.op) and not(hasTarget(q, row)))),
      movedLate' = (movedLate or (ok and row.late and Set("take", "buy", "give", "sell", "restore").contains(q.op))),
    }
  }
  action actions(plan: str): bool = {
    nondet s = SLOTS.oneOf()
    any { { nondet q = REQUESTS.filter(x => allowed(x, row)).oneOf() read(s, q) }, commit(plan, s), stop(s), passDeadline }
  }
  action step = stepTakeAsRead
  // 案1：譲渡の受け取りを、読んだ時の判定のまま確定する。
  action stepTakeAsRead = actions("takeAsRead")
  // 案2：買うことを、読んだ時の判定のまま確定する。
  action stepBuyAsRead = actions("buyAsRead")
  // 案3：譲渡の申し出とリセールを、読んだ時の判定のまま、行を上書きして確定する。
  action stepOfferAsRead = actions("offerAsRead")
  // 案4：持ち主の発券を、読んだ時の判定のまま確定する。
  action stepIssueAsRead = actions("issueAsRead")
  // 案5：期限の発券で、譲渡やリセールの行を消さない。
  action stepDeadlineKeepsOffer = actions("deadlineKeepsOffer")
  // 案6：確定の時点で、券の行だけを確かめる。
  action stepHolderUnchecked = actions("holderUnchecked")
  // 案7から案18：条件を一つだけ外す。
  action stepTakeAnyone = actions("takeAnyone")
  action stepBuyAnyPrice = actions("buyAnyPrice")
  action stepOfferAfterEnd = actions("offerAfterEnd")
  action stepOfferOverOffer = actions("offerOverOffer")
  action stepIssueOverOffer = actions("issueOverOffer")
  action stepDeadlineAfterEnd = actions("deadlineAfterEnd")
  action stepWithdrawAfterEnd = actions("withdrawAfterEnd")
  action stepGiveByFormer = actions("giveByFormer")
  action stepTakeBackByFormer = actions("takeBackByFormer")
  action stepIssueByFormer = actions("issueByFormer")
  action stepWithdrawFromNext = actions("withdrawFromNext")
  action stepTakeBackAnyOffer = actions("takeBackAnyOffer")
  // 案19：取り下げを、読んだ時の判定のまま確定する。
  action stepTakeBackAsRead = actions("takeBackAsRead")
  // 案20：断ることを、読んだ時の判定のまま確定する。
  action stepDeclineAsRead = actions("declineAsRead")
  // 案21：期限の21時を過ぎたかを、確かめない。
  action stepLateUnchecked = actions("lateUnchecked")
  // 案22：券を戻すことを、読んだ時の判定のまま確定する。
  action stepRestoreAsRead = actions("restoreAsRead")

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
}
