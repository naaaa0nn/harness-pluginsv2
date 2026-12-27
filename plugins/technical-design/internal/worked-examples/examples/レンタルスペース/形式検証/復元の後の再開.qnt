// データベースを過去の時点へ戻した後、何と照らして、いつ再開すれば、二人への約束も、二度の振込も起きないか。
// 設計の参照先 [記録を失ったとき](../全体.md#記録を失ったとき)
// 性質と、もとになる業務の決まり：
//   neverTwoPromised   時間の重なり「別々の予約が押さえる範囲を重ねない」
//   answerStays        申込みの答え「申込みの答えは一つで、一度決まれば変えない」。再開した記録に、成立したと伝えた予約がある
//   onlyChosenEnds     壊れ方の 誤操作からの復元「重なった約束を、どちらも消さずに早瀬へ渡す」。成立した約束が、人が決めないまま終わらない
//   paidOnce           振込の頼み直し「どの予約の売上も、決まった分だけを一度だけ払う」
//
// 場面：同じ部屋の同じ時間に、三つの求めが来る。a と b は代金が要る申込み、c は差額の無い変更で、カード会社に頼むことが無い。
// pay は、貸す人への一件の振込である。
// 失敗：記録を誤って消す。求めを消すと、その時間は空いて見え、振込の記録を消すと、まだ頼んでいないように見える。気づくまでに別の人の約束が入りうる。気づくまでほかの操作は続く。消す直前へ戻し、照合の途中でもう一度戻すこともある。
// 戻す前のデータベースも読めないときは、求めを残す前に書いた控えを見て、分からない求めが成立していたかを確かめた結果を受け取る。だれがどう確かめるかは写していない。
// 捨てたもの：取り消し、知らせの控え、貸す人の予定表。だれを残すかの決め方と、返す額。
//
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepBoth --invariants neverTwoPromised answerStays onlyChosenEnds paidOnce
//   stepOldOnly（止めたデータベースだけに照らす）、stepLost（戻す前のデータベースを読めない）も、同じように動かす。
//   quint test "復元の後の再開.qnt"
module restore {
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
  action step = stepBoth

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

  // 前件に届く例
  // 誤って消した後に、差額の無い変更が成立し、振込も頼む。両方を戻してから再開する。
  run restoredAndReopenedTest =
    init.then(mistake("")).then(accept(BOTH, "c")).then(tell("c")).then(transfer(BOTH)).then(rewind).expect(not(answerStays) or not(open))
      .then(putBack(BOTH, "c")).then(putBack(BOTH, "pay")).then(reopen(BOTH)).expect(answerStays and db == Set("c", "pay"))
  run restoredTwiceTest =
    init.then(mistake("")).then(accept(BOTH, "a")).then(charge("a")).then(tell("a")).then(rewind).then(putBack(BOTH, "a")).then(rewind)
      .then(putBack(BOTH, "a")).then(reopen(BOTH)).expect(answerStays)
  run reopenTooEarlyTest = init.then(mistake("")).then(accept(BOTH, "a")).then(rewind).then(reopen(BOTH)).fail()
  run closedWhileIsolatedTest = init.then(mistake("")).then(accept(BOTH, "a")).then(rewind).then(accept(BOTH, "b")).fail()
  run lostThenConfirmedTest =
    init.then(mistake("")).then(accept(BOTH, "c")).then(tell("c")).then(rewind).then(confirm(LOST, "c")).then(reopen(LOST)).expect(answerStays and db == Set("c"))
  run notedOnlyTest = init.then(mistake("")).then(noteOnly("a")).then(rewind).then(confirm(LOST, "a")).then(reopen(LOST)).then(accept(BOTH, "b")).expect(db == Set("b"))
  // 控えを書いてから確定するまでの間に、戻す時点が入る。
  run notedBeforeCommittedAfterTest =
    init.then(noteOnly("c")).then(mistake("")).then(accept(BOTH, "c")).then(tell("c")).then(rewind)
      .expect(unclear(LOST) == Set("c") and unclear({ ...LOST, byTime: true }) == Set())
  // 成立した a の時間を誤って消し、b にも成立したと伝えた。
  run overlapHandedTest =
    init.then(accept(BOTH, "a")).then(charge("a")).then(tell("a")).then(mistake("a")).then(accept(BOTH, "b")).then(charge("b")).then(tell("b"))
      .then(rewind).then(putBack(BOTH, "b")).then(reopen(BOTH)).expect(db == Set("a", "b") and handed == Set("a", "b") and ended == Set())
  // 決まるまで、その時間に新しい申込みを受けない。
  run closedUntilDecidedTest = overlapHandedTest.then(accept(BOTH, "c")).fail()
  // どちらを残すと決めても、もう一方だけが終わる。
  run decidedEitherWayTest = overlapHandedTest.then(decide("a")).expect(db == Set("b") and ended == Set("a") and neverTwoPromised)
  // 振込の記録を誤って消し、気づく前に、もう一度振り込もうとする。銀行に尋ねるので、一度だけになる。
  run paidThenForgottenTest = init.then(transfer(BOTH)).then(mistake("pay")).then(transfer(BOTH)).expect(bank == 1)
}
