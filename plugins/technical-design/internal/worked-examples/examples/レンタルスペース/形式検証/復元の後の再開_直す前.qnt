// 過去の時点へ戻した後の手順から、条件を一つずつ外すと何が起きるか。
// 設計の参照先 [記録を失ったとき](../全体.md#記録を失ったとき)
// 性質、前提、捨てたものは「復元の後の再開.qnt」と同じである。stepAsAgreed は今の手順のままで、ほかは条件を一つずつ外した形である。
module restore_before {
  type Plan = { old: bool, outside: bool, waits: bool, confirms: bool, byTime: bool, keeps: str, holds: bool, checksBank: bool }
  pure val BOTH: Plan = { old: true, outside: true, waits: true, confirms: false, byTime: false, keeps: "hand", holds: true, checksBank: true }
  // 戻す前のデータベースを読めないときの手順
  pure val LOST: Plan = { old: false, outside: true, waits: true, confirms: true, byTime: false, keeps: "hand", holds: true, checksBank: true }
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
  var ended: Set[str]     // 終わらせた求め
  var chosen: Set[str]    // 渡した後に、終わらせると人が決めた求め
  var handed: Set[str]    // 重なったので、人に渡し、決まるのを待っている約束
  var confirmed: Set[str]     // 確かめ終えた求め
  var bank: int           // 銀行が受け付けた振込の回数

  action init = all { db' = Set(), point' = Set(), old' = Set(), broken' = false, open' = true, card' = Set(), told' = Set(), bank' = 0, noted' = Set(), confirmed' = Set(), notedBefore' = Set(), ended' = Set(), chosen' = Set(), handed' = Set() }
  // 空いていれば受け付ける。重なって渡した時間は、決まるまで塞いでおく。
  action accept(p: Plan, x: str): bool = all {
    open, not(ended.contains(x)), if (p.holds) db.intersect(ASKS) == Set() else if (handed != Set()) true else db.intersect(ASKS) == Set(), db' = db.union(Set(x)),
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted.union(Set(x)), confirmed' = confirmed, notedBefore' = notedBefore, ended' = ended, chosen' = chosen, handed' = handed,
  }
  // 控えを書いた後、求めを残す前に止まる。
  action noteOnly(x: str): bool = all {
    open, noted' = noted.union(Set(x)), confirmed' = confirmed,
    db' = db, point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, notedBefore' = notedBefore, ended' = ended, chosen' = chosen, handed' = handed,
  }
  action charge(x: str): bool = all {
    open, PAID.contains(x), db.contains(x), card' = card.union(Set(x)),
    db' = db, point' = point, old' = old, broken' = broken, open' = open, told' = told, bank' = bank, noted' = noted, confirmed' = confirmed, notedBefore' = notedBefore, ended' = ended, chosen' = chosen, handed' = handed,
  }
  action tell(x: str): bool = all {
    open, db.contains(x), PAID.contains(x) implies card.contains(x), told' = told.union(Set(x)),
    db' = db, point' = point, old' = old, broken' = broken, open' = open, card' = card, bank' = bank, noted' = noted, confirmed' = confirmed, notedBefore' = notedBefore, ended' = ended, chosen' = chosen, handed' = handed,
  }
  // 渡した約束のうち、終わらせる方を人が決めた結果を受け取る。どちらになるかは、写していない。
  action decide(x: str): bool = all {
    open, handed.contains(x), db' = db.exclude(Set(x)), ended' = ended.union(Set(x)), chosen' = chosen.union(Set(x)), handed' = Set(),
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, confirmed' = confirmed, notedBefore' = notedBefore,
  }
  // 振込を頼むと残し、同じ振込を銀行が受け付けていないかを尋ねてから頼む。受け付けていれば、記録だけを残す。
  action transfer(p: Plan): bool = all {
    open, not(db.contains("pay")), db' = db.union(Set("pay")), bank' = if (p.checksBank and bank > 0) bank else bank + 1, noted' = noted, confirmed' = confirmed,
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, notedBefore' = notedBefore, ended' = ended, chosen' = chosen, handed' = handed,
  }
  // x を誤って消す。"" は、求めにも振込にも関わりの無い記録を消した場合である。
  action mistake(x: str): bool = all {
    open, not(broken), x == "" or db.contains(x), broken' = true, point' = db,
    db' = db.exclude(Set(x)), old' = old, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, confirmed' = confirmed, notedBefore' = noted, ended' = ended, chosen' = chosen, handed' = handed,
  }
  // 受付を止め、消す直前へ戻す。照合の途中で、もう一度戻すこともある。人が終わらせると決めた約束は、戻さない。
  action rewind = all {
    broken, db' = point.exclude(ended), old' = if (open) db else old, open' = false,
    point' = point, broken' = broken, card' = card, told' = told, bank' = bank, noted' = noted, confirmed' = Set(), notedBefore' = notedBefore, ended' = ended, chosen' = chosen, handed' = if (handed.subseteq(point)) handed else Set(),
  }
  def missing(p: Plan): Set[str] =
    (if (p.old) old else Set()).union(if (p.outside) card.union(if (bank > 0) Set("pay") else Set()) else Set()).exclude(db).exclude(ended)
  def rival(x: str): Set[str] = db.intersect(ASKS).exclude(Set(x))
  // x を戻すと、成立した約束どうしが重なるか
  def clashes(x: str): bool = ASKS.contains(x) and told.contains(x) and rival(x).intersect(told) != Set()
  // 成立していない求めが重なれば、成立した約束を残す。どちらも成立していなければ、先に受け付けた、戻した記録にある方を残す。
  def loser(p: Plan, x: str): Set[str] = {
    if (not(ASKS.contains(x)) or rival(x) == Set()) Set()
    else if (clashes(x)) (if (p.keeps == "drop") Set(x) else Set())
    else if (told.contains(x)) rival(x) else Set(x)
  }
  // 重なった約束を、どちらも消さずに人へ渡す。
  def handOver(p: Plan, x: str): Set[str] = if (p.keeps == "hand" and clashes(x)) rival(x).union(Set(x)) else handed
  action putBack(p: Plan, x: str): bool = all {
    not(open), missing(p).contains(x), db' = db.union(Set(x)).exclude(loser(p, x)), ended' = ended.union(loser(p, x)), handed' = handOver(p, x),
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, confirmed' = confirmed, notedBefore' = notedBefore, chosen' = chosen,
  }
  def unclear(p: Plan): Set[str] = noted.exclude(if (p.byTime) notedBefore else Set()).exclude(db).exclude(confirmed).exclude(ended)
  // 確かめた結果を受け取る。成立していれば、約束として戻す。
  action confirm(p: Plan, x: str): bool = all {
    not(open), p.confirms, unclear(p).contains(x), confirmed' = confirmed.union(Set(x)),
    db' = if (told.contains(x)) db.union(Set(x)).exclude(loser(p, x)) else db,
    ended' = if (told.contains(x)) ended.union(loser(p, x)) else ended,
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, notedBefore' = notedBefore, chosen' = chosen, handed' = if (told.contains(x)) handOver(p, x) else handed,
  }
  action reopen(p: Plan): bool = all {
    not(open), p.waits implies missing(p) == Set(), (p.confirms and p.waits) implies unclear(p) == Set(), open' = true, broken' = false,
    db' = db, point' = point, old' = old, card' = card, told' = told, bank' = bank, noted' = noted, confirmed' = confirmed, notedBefore' = notedBefore, ended' = ended, chosen' = chosen, handed' = handed,
  }
  action stutter = all { db' = db, point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, confirmed' = confirmed, notedBefore' = notedBefore, ended' = ended, chosen' = chosen, handed' = handed }
  action stepOf(p: Plan): bool = {
    nondet x = Set("a", "b", "c", "pay").oneOf()
    any { all { x != "pay", any { accept(p, x), noteOnly(x), charge(x), tell(x), decide(x) } }, transfer(p), mistake(""), mistake(x), rewind, putBack(p, x), confirm(p, x), reopen(p), stutter }
  }
  action stepBoth = stepOf(BOTH)
  action stepOldOnly = stepOf({ ...BOTH, outside: false })
  action stepLost = stepOf(LOST)
  action step = stepAsAgreed
  action stepAsAgreed = stepBoth

  // 誤って消してから気づくまでは、別の人の約束が入ることを防げない。
  // 直した後には残さない。
  val settled = open and not(broken)
  // 重なったまま残るのは、人に渡して決まるのを待っている約束だけである。
  val neverTwoPromised = settled implies {
    val kept = told.exclude(ended)
    val held = db.intersect(ASKS)
    and { kept.size() <= 1 or kept == handed, held.size() <= 1 or held == handed }
  }
  val answerStays = settled implies told.exclude(ended).subseteq(db)
  val onlyChosenEnds = told.intersect(ended).subseteq(chosen)
  val paidOnce = bank <= 1

  // 戻す前のデータベースを見ず、カード会社と銀行の記録だけに照らす。
  action stepOutsideOnly = stepOf({ ...BOTH, old: false })
  // 欠けを戻し終える前に、再開する。
  action stepReopenEarly = stepOf({ ...BOTH, waits: false })
  // 重なった約束を写したまま、だれにも渡さない。
  action stepCopyBoth = stepOf({ ...BOTH, keeps: "both" })
  // 重なった約束の一方を、人が決める前に終わらせる。
  action stepDropOne = stepOf({ ...BOTH, keeps: "drop" })
  // 決まるまでの間、その時間を塞がない。
  action stepOpenWhileWaiting = stepOf({ ...BOTH, holds: false })
  // 振り込む前に、同じ振込を受け付けていないかを、銀行に尋ねない。
  action stepNoBankCheck = stepOf({ ...BOTH, checksBank: false })
  // 分からない求めを確かめ終える前に、再開する。
  action stepLostEarly = stepOf({ ...LOST, waits: false })
  // 控えを、戻した時点より後に書いたものだけに絞る。
  action stepLostByTime = stepOf({ ...LOST, byTime: true })
}
