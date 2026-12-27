// データベースを過去の時点へ戻した後、何と照らして、いつ再開すれば、二人への約束も、二度の振込も起きないか。
// 性質と、もとになる業務の決まり：
//   neverTwoPromised   RULE-1「別々の予約が押さえる範囲を重ねない」
//   answerStays        RULE-8「申込みの答えは一つで、一度決まれば変えない」。再開した記録に、成立したと伝えた予約がある
//   firstKept          RULE-25「先に成立した約束を残す」
//   usingKept          RULE-25「どちらかが使い始めていれば、使っている人の約束を残す」
//                      firstKept と usingKept は、RULE-26 により、開けた後に見つかった約束にも当てる
//   paidOnce           RULE-24「どの予約の売上も、決まった分だけを一度だけ払う」
//
// 場面：同じ部屋の同じ時間に、三つの求めが来る。a と b は代金が要る申込み、c は差額の無い変更で、カード会社に頼むことが無い。
// pay は、貸す人への一件の振込である。
// 失敗：記録を誤って消す。求めを消すと、その時間は空いて見え、気づくまでに別の人の約束が入りうる。気づくまでほかの操作は続く。消す直前へ戻し、照合の途中でもう一度戻すこともある。
// 戻す前のデータベースも読めないときは、求めを残す前に書いた控えを見て、二人に尋ねる。決める期限が来たら、分からない求めを残して部屋を開け、その後で記録が見つかることもある。
// 捨てたもの：決める期限の長さ（期限は、尋ね終える前のいつでも来うる）、示された額の支払い、取り消し、知らせの控え、貸す人の予定表。返金は、返す義務が決まる所まで。振込の記録は、誤って消さないとする。
//
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepBoth --invariants neverTwoPromised answerStays firstKept usingKept paidOnce → 違反なし。止めたデータベースと、カード会社と銀行の記録の両方に照らす
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepOldOnly --invariants neverTwoPromised answerStays firstKept usingKept paidOnce → 違反なし。止めたデータベースだけに照らす
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepOutsideOnly --invariants answerStays
//     → 違反。カード会社と銀行の記録だけに照らすと、差額の無い変更が消えたことに気づけない。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepOutsideOnly --invariants neverTwoPromised
//     → 違反。同じ順序で、消えた変更の時間を、別の人にも約束する。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepReopenEarly --invariants neverTwoPromised
//     → 違反。欠けを戻し終える前に再開する。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepReopenEarly --invariants paidOnce
//     → 違反。欠けを戻し終える前に外部への依頼を再開すると、同じ振込を二度頼む。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepLost --invariants neverTwoPromised answerStays firstKept usingKept paidOnce → 違反なし。戻す前のデータベースを読めず、控えのある求めをすべて尋ねてから再開する
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepLostLimit --invariants neverTwoPromised answerStays firstKept usingKept paidOnce → 違反なし。期限が来たら見つかっていないと残して開け、後で見つかれば重なりを直す
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepLostLimitCopied --invariants neverTwoPromised
//     → 違反。開けた後に見つかった約束を、重なりを直さずに戻す。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepLostLimitDropped --invariants answerStays
//     → 違反。見つかっていない予約を無かったことにし、後で見つかっても戻さない。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepLostLimitLater --invariants firstKept
//     → 違反。後で見つかった約束と重なったとき、後の人の約束を残す。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepLostEarly --invariants neverTwoPromised
//     → 違反。尋ね終える前に、分からない求めを残さずに再開する。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepLostByTime --invariants neverTwoPromised
//     → 違反。戻した時点より後に書いた控えだけを見ると、控えが前で確定が後の求めを見落とす。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepCopyBoth --invariants neverTwoPromised
//     → 違反。誤って消した時間に入った別の人の約束を、そのまま写す。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepKeepLater --invariants firstKept
//     → 違反。重なったとき、後の人の約束を残す。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepFirstEvenIfUsing --invariants usingKept
//     → 違反。使い始めた人がいても、先に成立した方を残す。
//   quint test "復元の後の再開.qnt" → 欠けを戻して再開するまでの例
module restore {
  type Plan = { old: bool, outside: bool, waits: bool, asks: bool, byTime: bool, keeps: str, limit: bool, late: str }
  pure val BOTH: Plan = { old: true, outside: true, waits: true, asks: false, byTime: false, keeps: "first", limit: false, late: "resolve" }
  // 戻す前のデータベースを読めないときの手順
  pure val LOST: Plan = { old: false, outside: true, waits: true, asks: true, byTime: false, keeps: "first", limit: false, late: "resolve" }
  // limit は、決める期限が来たら、分からない求めを見つかっていないと残して開ける。late は、開けた後に見つかった約束の扱いで、
  // resolve（重なりを直して戻す）、copy（重なったまま戻す）、drop（無かったことにして戻さない）のどれかである。
  pure val LOST_LIMIT: Plan = { ...LOST, limit: true }
  pure val ASKS: Set[str] = Set("a", "b", "c")
  pure val PAID: Set[str] = Set("a", "b")

  var db: Set[str]        // いま使うデータベースにある記録
  var point: Set[str]     // 誤って消す直前の記録
  var old: Set[str]       // 止めて残した、戻す前のデータベースの記録
  var broken: bool        // 誤って消した
  var open: bool          // 受付と、外部への依頼を動かしている
  var card: Set[str]      // カード会社が受け取った代金
  var told: Set[str]      // 成立したと伝えた求め
  var noted: Set[str]     // 求めを残す前に書いた控えがある求め
  var notedBefore: Set[str] // 戻す時点より前に書いた控え
  var ended: Set[str]     // 重なったので終わらせ、全額を返すと決めた求め
  var first: str          // 最初に成立したと伝えた求め
  var using: str          // その時間を使い始めた求め。"" は、だれも使っていない
  var asked: Set[str]     // 二人に尋ね終えた求め
  var unfound: Set[str]   // 期限までに分からず、見つかっていないと残して部屋を開けた求め
  var bank: int           // 銀行が受け付けた振込の回数

  action init = all { db' = Set(), point' = Set(), old' = Set(), broken' = false, open' = true, card' = Set(), told' = Set(), bank' = 0, noted' = Set(), asked' = Set(), unfound' = Set(), notedBefore' = Set(), ended' = Set(), first' = "", using' = "" }
  // 空いていれば受け付ける。
  action accept(x: str): bool = all {
    open, not(ended.contains(x)), not(unfound.contains(x)), db.intersect(ASKS) == Set(), db' = db.union(Set(x)),
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted.union(Set(x)), asked' = asked, unfound' = unfound, notedBefore' = notedBefore, ended' = ended, first' = first, using' = using,
  }
  // 控えを書いた後、求めを残す前に止まる。
  action noteOnly(x: str): bool = all {
    open, not(unfound.contains(x)), noted' = noted.union(Set(x)), asked' = asked, unfound' = unfound,
    db' = db, point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, notedBefore' = notedBefore, ended' = ended, first' = first, using' = using,
  }
  action charge(x: str): bool = all {
    open, PAID.contains(x), db.contains(x), card' = card.union(Set(x)),
    db' = db, point' = point, old' = old, broken' = broken, open' = open, told' = told, bank' = bank, noted' = noted, asked' = asked, unfound' = unfound, notedBefore' = notedBefore, ended' = ended, first' = first, using' = using,
  }
  action tell(x: str): bool = all {
    open, db.contains(x), PAID.contains(x) implies card.contains(x), told' = told.union(Set(x)),
    db' = db, point' = point, old' = old, broken' = broken, open' = open, card' = card, bank' = bank, noted' = noted, asked' = asked, unfound' = unfound, notedBefore' = notedBefore, ended' = ended, first' = if (first == "") x else first, using' = using,
  }
  // 成立したと聞いた人が、部屋を使い始める。受付が止まっていても、使い始める。一つの部屋を使えるのは一人である。
  action startUsing(x: str): bool = all {
    told.contains(x), not(ended.contains(x)), using == "", using' = x,
    db' = db, point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, asked' = asked, unfound' = unfound, notedBefore' = notedBefore, ended' = ended, first' = first,
  }
  // 振込を頼むと残してから、一度だけ頼む。
  action transfer = all {
    open, not(db.contains("pay")), db' = db.union(Set("pay")), bank' = bank + 1, noted' = noted, asked' = asked, unfound' = unfound,
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, notedBefore' = notedBefore, ended' = ended, first' = first, using' = using,
  }
  // x を誤って消す。"" は、求めにも振込にも関わりの無い記録を消した場合である。
  action mistake(x: str): bool = all {
    open, not(broken), x == "" or db.contains(x), broken' = true, point' = db,
    db' = db.exclude(Set(x)), old' = old, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, asked' = asked, unfound' = unfound, notedBefore' = noted, ended' = ended, first' = first, using' = using,
  }
  // 受付を止め、消す直前へ戻す。照合の途中で、もう一度戻すこともある。
  action rewind = all {
    broken, db' = point, old' = if (open) db else old, open' = false,
    point' = point, broken' = broken, card' = card, told' = told, bank' = bank, noted' = noted, asked' = Set(), unfound' = unfound, notedBefore' = notedBefore, ended' = ended, first' = first, using' = using,
  }
  def missing(p: Plan): Set[str] =
    (if (p.old) old else Set()).union(if (p.outside) card.union(if (bank > 0) Set("pay") else Set()) else Set()).exclude(db).exclude(ended)
  // x を戻すとき、同じ時間にある別の求めと重なれば、使い始めた方を残し、だれも使っていなければ、先に成立した方を残す。どちらも成立していなければ、戻した記録にある方を残す。
  def loser(p: Plan, x: str): Set[str] = {
    val rival = db.intersect(ASKS).exclude(Set(x))
    val xFirst = told.contains(x) and (first == x or rival.intersect(told) == Set())
    val inUse = p.keeps == "first" and using != "" and rival.union(Set(x)).contains(using)
    if (not(ASKS.contains(x)) or p.keeps == "both") Set()
    else if (rival == Set()) Set()
    else if (inUse) (if (using == x) rival else Set(x))
    else if (if (p.keeps == "later") not(xFirst) else xFirst) rival else Set(x)
  }
  action putBack(p: Plan, x: str): bool = all {
    not(open), missing(p).contains(x), db' = db.union(Set(x)).exclude(loser(p, x)), ended' = ended.union(loser(p, x)),
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, asked' = asked, unfound' = unfound, notedBefore' = notedBefore, first' = first, using' = using,
  }
  def unclear(p: Plan): Set[str] = noted.exclude(if (p.byTime) notedBefore else Set()).exclude(db).exclude(asked).exclude(ended)
  // 二人に尋ねる。成立したと知らされていれば、約束として戻す。
  action ask(p: Plan, x: str): bool = all {
    not(open), p.asks, unclear(p).contains(x), asked' = asked.union(Set(x)), unfound' = unfound.exclude(Set(x)),
    db' = if (told.contains(x)) db.union(Set(x)).exclude(loser(p, x)) else db,
    ended' = if (told.contains(x)) ended.union(loser(p, x)) else ended,
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, notedBefore' = notedBefore, first' = first, using' = using,
  }
  action reopen(p: Plan): bool = all {
    not(open), p.waits implies missing(p) == Set(), (p.asks and p.waits) implies unclear(p) == Set(), open' = true, broken' = false,
    db' = db, point' = point, old' = old, card' = card, told' = told, bank' = bank, noted' = noted, asked' = asked, unfound' = unfound, notedBefore' = notedBefore, ended' = ended, first' = first, using' = using,
  }
  // 決める期限が来た。外の記録に照らし終えていれば、分からない求めを見つかっていないと残して開ける。
  action timeUp(p: Plan): bool = all {
    not(open), p.limit, missing(p) == Set(), unclear(p) != Set(), open' = true, broken' = false, unfound' = unfound.union(unclear(p)), asked' = asked,
    db' = db, point' = point, old' = old, card' = card, told' = told, bank' = bank, noted' = noted, notedBefore' = notedBefore, ended' = ended, first' = first, using' = using,
  }
  // 開けた後に、成立していた約束の記録が見つかる。成立していなかった求めの記録は、どこにも無いので見つからない。
  action found(p: Plan, x: str): bool = {
    val out = if (p.late == "resolve") loser(p, x) else Set()
    all {
      open, unfound.contains(x), told.contains(x), unfound' = unfound.exclude(Set(x)), asked' = asked,
      db' = if (p.late == "drop") db else db.union(Set(x)).exclude(out), ended' = ended.union(out),
      point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, notedBefore' = notedBefore, first' = first, using' = using,
    }
  }
  action stutter = all { db' = db, point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, asked' = asked, unfound' = unfound, notedBefore' = notedBefore, ended' = ended, first' = first, using' = using }
  action stepOf(p: Plan): bool = {
    nondet x = Set("a", "b", "c", "pay").oneOf()
    any { all { x != "pay", any { accept(x), noteOnly(x), charge(x), tell(x), startUsing(x) } }, transfer, mistake(""), all { x != "pay", mistake(x) }, rewind, putBack(p, x), ask(p, x), reopen(p), timeUp(p), found(p, x), stutter }
  }
  action stepBoth = stepOf(BOTH)
  action stepOldOnly = stepOf({ ...BOTH, outside: false })
  action stepOutsideOnly = stepOf({ ...BOTH, old: false })
  action stepReopenEarly = stepOf({ ...BOTH, waits: false })
  action stepLost = stepOf(LOST)
  action stepLostLimit = stepOf(LOST_LIMIT)
  action stepLostLimitCopied = stepOf({ ...LOST_LIMIT, late: "copy" })
  action stepLostLimitDropped = stepOf({ ...LOST_LIMIT, late: "drop" })
  action stepLostLimitLater = stepOf({ ...LOST_LIMIT, keeps: "later" })
  action stepLostEarly = stepOf({ ...LOST, waits: false })
  action stepLostByTime = stepOf({ ...LOST, byTime: true })
  action stepCopyBoth = stepOf({ ...BOTH, keeps: "both" })
  action stepKeepLater = stepOf({ ...BOTH, keeps: "later" })
  action stepFirstEvenIfUsing = stepOf({ ...BOTH, keeps: "firstAlways" })
  action step = stepBoth

  // 誤って消してから気づくまでと、期限で開けてから成立していた約束の記録が見つかるまでは、別の人の約束が入ることを防げない。
  // 直した後には残さない。
  val settled = open and not(broken) and unfound.intersect(told) == Set()
  val neverTwoPromised = settled implies (told.exclude(ended).size() <= 1 and db.intersect(ASKS).size() <= 1)
  val answerStays = settled implies told.exclude(ended).subseteq(db)
  val firstKept = ended.contains(first) implies (using != "" and using != first)
  val usingKept = not(ended.contains(using))
  val paidOnce = bank <= 1

  // 誤って消した後に、差額の無い変更が成立し、振込も頼む。両方を戻してから再開する。
  run restoredAndReopenedTest =
    init.then(mistake("")).then(accept("c")).then(tell("c")).then(transfer).then(rewind).expect(not(answerStays) or not(open))
      .then(putBack(BOTH, "c")).then(putBack(BOTH, "pay")).then(reopen(BOTH)).expect(answerStays and db == Set("c", "pay"))
  run restoredTwiceTest =
    init.then(mistake("")).then(accept("a")).then(charge("a")).then(tell("a")).then(rewind).then(putBack(BOTH, "a")).then(rewind)
      .then(putBack(BOTH, "a")).then(reopen(BOTH)).expect(answerStays)
  run reopenTooEarlyTest = init.then(mistake("")).then(accept("a")).then(rewind).then(reopen(BOTH)).fail()
  run closedWhileIsolatedTest = init.then(mistake("")).then(accept("a")).then(rewind).then(accept("b")).fail()
  run lostThenAskedTest =
    init.then(mistake("")).then(accept("c")).then(tell("c")).then(rewind).then(ask(LOST, "c")).then(reopen(LOST)).expect(answerStays and db == Set("c"))
  // 期限で開け、b の約束が入った後に、先に成立した c の記録が見つかる。
  run foundAfterLimitTest =
    init.then(mistake("")).then(accept("c")).then(tell("c")).then(rewind).then(timeUp(LOST_LIMIT)).expect(open and unfound == Set("c"))
      .then(accept("b")).then(charge("b")).then(tell("b")).expect(not(settled))
      .then(found(LOST_LIMIT, "c")).expect(settled and db == Set("c") and ended == Set("b"))
  // 後から成立した b が使い始めた後に、c の記録が見つかる。
  run foundWhileUsingTest =
    init.then(mistake("")).then(accept("c")).then(tell("c")).then(rewind).then(timeUp(LOST_LIMIT)).then(accept("b")).then(charge("b")).then(tell("b"))
      .then(startUsing("b")).then(found(LOST_LIMIT, "c")).expect(settled and db == Set("b") and ended == Set("c"))
  // 成立していなかった求めは、見つからないまま、部屋を貸し続ける。
  run neverFoundTest =
    init.then(mistake("")).then(noteOnly("a")).then(rewind).then(timeUp(LOST_LIMIT)).then(accept("b")).then(charge("b")).then(tell("b")).expect(settled)
      .then(found(LOST_LIMIT, "a")).fail()
  run notedOnlyTest = init.then(mistake("")).then(noteOnly("a")).then(rewind).then(ask(LOST, "a")).then(reopen(LOST)).then(accept("b")).expect(db == Set("b"))
  // 控えを書いてから確定するまでの間に、戻す時点が入る。
  run notedBeforeCommittedAfterTest =
    init.then(noteOnly("c")).then(mistake("")).then(accept("c")).then(tell("c")).then(rewind)
      .expect(unclear(LOST) == Set("c") and unclear({ ...LOST, byTime: true }) == Set())
  // 成立した a の時間を誤って消し、b にも成立したと伝えた。
  run laterPromiseEndedTest =
    init.then(accept("a")).then(charge("a")).then(tell("a")).then(mistake("a")).then(accept("b")).then(charge("b")).then(tell("b"))
      .then(rewind).then(putBack(BOTH, "b")).then(reopen(BOTH)).expect(db == Set("a") and ended == Set("b"))
  // 後から成立した b が使い始めた後に、重なりが分かる。
  run usingKeptTest =
    init.then(accept("a")).then(charge("a")).then(tell("a")).then(mistake("a")).then(accept("b")).then(charge("b")).then(tell("b")).then(startUsing("b"))
      .then(rewind).then(putBack(BOTH, "b")).then(reopen(BOTH)).expect(db == Set("b") and ended == Set("a"))
}
