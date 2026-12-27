// 過去の時点へ戻した後の手順から、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「復元の後の再開.qnt」と同じである。stepAsAgreed は今の手順のままで、ほかは条件を一つずつ外した形である。
module restore_before {
  type Plan = { old: bool, outside: bool, waits: bool, asks: bool, byTime: bool, keeps: str, limit: bool, late: str, checksBank: bool }
  pure val BOTH: Plan = { old: true, outside: true, waits: true, asks: false, byTime: false, keeps: "first", limit: false, late: "resolve", checksBank: true }
  // 戻す前のデータベースを読めないときの手順
  pure val LOST: Plan = { old: false, outside: true, waits: true, asks: true, byTime: false, keeps: "first", limit: false, late: "resolve", checksBank: true }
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
  // 振込を頼むと残し、同じ振込を銀行が受け付けていないかを尋ねてから頼む。受け付けていれば、記録だけを残す。
  action transfer(p: Plan): bool = all {
    open, not(db.contains("pay")), db' = db.union(Set("pay")), bank' = if (p.checksBank and bank > 0) bank else bank + 1, noted' = noted, asked' = asked, unfound' = unfound,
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
    any { all { x != "pay", any { accept(x), noteOnly(x), charge(x), tell(x), startUsing(x) } }, transfer(p), mistake(""), mistake(x), rewind, putBack(p, x), ask(p, x), reopen(p), timeUp(p), found(p, x), stutter }
  }
  action stepBoth = stepOf(BOTH)
  action stepOldOnly = stepOf({ ...BOTH, outside: false })
  action stepLost = stepOf(LOST)
  action stepLostLimit = stepOf(LOST_LIMIT)
  action step = stepAsAgreed
  action stepAsAgreed = stepBoth

  // 誤って消してから気づくまでと、期限で開けてから成立していた約束の記録が見つかるまでは、別の人の約束が入ることを防げない。
  // 直した後には残さない。
  val settled = open and not(broken) and unfound.intersect(told) == Set()
  val neverTwoPromised = settled implies (told.exclude(ended).size() <= 1 and db.intersect(ASKS).size() <= 1)
  val answerStays = settled implies told.exclude(ended).subseteq(db)
  val firstKept = ended.contains(first) implies (using != "" and using != first)
  val usingKept = not(ended.contains(using))
  val paidOnce = bank <= 1

  // 戻す前のデータベースを見ず、カード会社と銀行の記録だけに照らす。
  action stepOutsideOnly = stepOf({ ...BOTH, old: false })
  // 欠けを戻し終える前に、再開する。
  action stepReopenEarly = stepOf({ ...BOTH, waits: false })
  // 誤って消した時間に入った別の人の約束を、重なったまま写す。
  action stepCopyBoth = stepOf({ ...BOTH, keeps: "both" })
  // 重なったとき、後の人の約束を残す。
  action stepKeepLater = stepOf({ ...BOTH, keeps: "later" })
  // 使い始めた人がいても、先に成立した方を残す。
  action stepFirstEvenIfUsing = stepOf({ ...BOTH, keeps: "firstAlways" })
  // 振り込む前に、同じ振込を受け付けていないかを、銀行に尋ねない。
  action stepNoBankCheck = stepOf({ ...BOTH, checksBank: false })
  // 二人に尋ね終える前に、分からない求めを残さずに再開する。
  action stepLostEarly = stepOf({ ...LOST, waits: false })
  // 控えを、戻した時点より後に書いたものだけに絞る。
  action stepLostByTime = stepOf({ ...LOST, byTime: true })
  // 開けた後に見つかった約束を、重なったまま戻す。
  action stepLostLimitCopied = stepOf({ ...LOST_LIMIT, late: "copy" })
  // 見つかっていない予約を無かったことにし、後で見つかっても戻さない。
  action stepLostLimitDropped = stepOf({ ...LOST_LIMIT, late: "drop" })
  // 後で見つかった約束と重なったとき、後の人の約束を残す。
  action stepLostLimitLater = stepOf({ ...LOST_LIMIT, keeps: "later" })
}
