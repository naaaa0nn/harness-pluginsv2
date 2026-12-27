// 券の操作の重なり.qnt で、確定する時に確かめる条件を、一つずつ外す。plan が、外した条件の名前である。asAgreed は、今の決まりと同じに動く。
// 行、操作、数、性質の意味は、券の操作の重なり.qnt と同じである。…AsRead は、読んだ時の判定のまま確定する形、ほかは、条件を一つだけ外した形である。
// どの plan でどの性質が落ちるかは、検証の記録.md にある。無作為の実行（quint run）では出にくい違反があるので、すべての状態を調べる quint verify を使う。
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
  // plan ごとに、読んだ時の判定のまま確定する操作。発券と取り上げの行は、一枚の券に一つしか足せない。
  pure def asRead(plan: str, q: Request, r: Row): bool = or {
    plan == "takeAsRead" and q.op == "take",
    plan == "buyAsRead" and q.op == "buy",
    plan == "offerAsRead" and Set("give", "sell").contains(q.op),
    plan == "issueAsRead" and q.op == "issue" and r.ending == "",
    // 条件を一つだけ外す。
    plan == "takeAnyone" and q.op == "take" and not(r.late) and r.ending == "" and r.recipient != "",
    plan == "takeAfterEnd" and q.op == "take" and not(r.late) and r.recipient == q.who,
    plan == "buyOwn" and q.op == "buy" and not(r.late) and r.ending == "" and r.price == q.price,
    plan == "takeBackAfterEnd" and q.op == "takeBack" and hasTarget(q, r) and q.who == r.holder,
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
    val byValue = plan == "targetByValue" or (q.op == "takeBack" and Set("takeBackAsRead", "takeBackAnyOffer").contains(plan)) or (q.op == "decline" and plan == "declineAsRead")
    val ok = q != IDLE and (byValue or not(ended.contains(s))) and (allowed(q, row) or asRead(plan, q, row))
    all {
      q != IDLE, reading' = reading.set(s, IDLE), ended' = ended.union(if (ok and not(noOffer(row))) SLOTS.filter(x => Set("takeBack", "decline").contains(reading.get(x).op)) else Set()).exclude(Set(s)), was' = stateOf(row),
      row' = if (ok) result(plan, q, row) else row,
      issuedTo' = if (ok and q.op == "issue" and plan != "holderUnchecked") q.who else if (ok and Set("issue", "deadline").contains(q.op)) row.holder else issuedTo,
      movedUnoffered' = (movedUnoffered or (ok and ((q.op == "take" and row.recipient != q.who) or (q.op == "buy" and row.price == 0)))),
      paidOther' = (paidOther or (ok and q.op == "buy" and row.price != q.price)),
      strangerActed' = (strangerActed or (ok and Set("give", "sell", "takeBack", "issue", "withdraw").contains(q.op) and row.holder != q.who)),
      tookBackOther' = (tookBackOther or (ok and Set("takeBack", "decline").contains(q.op) and (ended.contains(s) or not(hasTarget(q, row))))),
      movedLate' = (movedLate or (ok and row.late and Set("take", "buy", "give", "sell", "restore").contains(q.op))),
    }
  }
  action actions(plan: str): bool = {
    nondet s = SLOTS.oneOf()
    any { { nondet q = REQUESTS.filter(x => allowed(x, row)).oneOf() read(s, q) }, commit(plan, s), stop(s), passDeadline }
  }
  action step = stepAsAgreed
  action stepAsAgreed = actions("asAgreed")                   // 決まりを変えない。どの性質も通る
  action stepTakeAsRead = actions("takeAsRead")               // 譲渡の受け取り
  action stepBuyAsRead = actions("buyAsRead")                 // 買うこと
  action stepOfferAsRead = actions("offerAsRead")             // 申し出とリセールへの出品。行を上書きする
  action stepIssueAsRead = actions("issueAsRead")             // 持ち主の発券
  action stepTakeBackAsRead = actions("takeBackAsRead")       // 取り下げ
  action stepDeclineAsRead = actions("declineAsRead")         // 断ること
  action stepRestoreAsRead = actions("restoreAsRead")         // 取り上げた券を戻すこと
  action stepTakeAnyone = actions("takeAnyone")               // 受け取る人が、申し出の相手かを確かめない
  action stepTakeAfterEnd = actions("takeAfterEnd")           // 受け取る時に、発券も取り上げもされていないことを確かめない
  action stepBuyAnyPrice = actions("buyAnyPrice")             // 買う人が見た値段のままかを確かめない
  action stepBuyOwn = actions("buyOwn")                       // 買う人が、持ち主自身でないことを確かめない
  action stepOfferAfterEnd = actions("offerAfterEnd")         // 出す時に、発券も取り上げもされていないことを確かめない
  action stepOfferOverOffer = actions("offerOverOffer")       // 出す時に、ほかの申し出や出品が無いことを確かめない
  action stepIssueOverOffer = actions("issueOverOffer")       // 持ち主が発券する時に、申し出や出品が無いことを確かめない
  action stepDeadlineKeepsOffer = actions("deadlineKeepsOffer")// 期限の発券で、申し出や出品を一緒に終わらせない
  action stepDeadlineAfterEnd = actions("deadlineAfterEnd")   // 期限の発券で、取り上げた券かを確かめない
  action stepWithdrawAfterEnd = actions("withdrawAfterEnd")   // 取り上げる時に、発券した券かを確かめない
  action stepHolderUnchecked = actions("holderUnchecked")     // 求めた人がいまも持ち主かを、どの操作でも確かめない
  action stepGiveByFormer = actions("giveByFormer")           // そのうち、出す時だけ
  action stepTakeBackByFormer = actions("takeBackByFormer")   // そのうち、取り下げる時だけ
  action stepIssueByFormer = actions("issueByFormer")         // そのうち、発券する時だけ
  action stepWithdrawFromNext = actions("withdrawFromNext")   // 取り上げる時に、出品した人がいまも持ち主かを確かめない
  action stepTakeBackAnyOffer = actions("takeBackAnyOffer")   // 取り下げる時に、対象の申し出や出品のままかを確かめない
  action stepTargetByValue = actions("targetByValue")         // 申し出や出品を、番号でなく、相手と値段で見分ける
  action stepTakeBackAfterEnd = actions("takeBackAfterEnd")   // 取り下げる時に、発券も取り上げもされていないことを確かめない
  action stepLateUnchecked = actions("lateUnchecked")         // 21時を過ぎたかを、どの操作でも確かめない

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
