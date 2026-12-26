// データベースを過去の時点へ戻した後、何と照らして、いつ再開すれば、二人への約束も、二度の振込も起きないか。
// 性質と、もとになる業務の決まり：
//   neverTwoPromised   貸し出せる時間の業務知識 状態不変条件1「別々の予約が押さえている範囲は、重ならない」
//   answerStays        申込みと成立の業務知識 状態不変条件1「申込みの答えは一つで、一度決まれば変わらない」。再開した記録に、成立したと伝えた予約がある
//   paidOnce           貸す人への精算の業務の目的 結果3「どの予約の売上も、決まった分だけが、一度だけ払われる」
//
// 場面：同じ部屋の同じ時間に、三つの求めが来る。a と b は代金が要る申込み、c は差額の無い変更で、カード会社に頼むことが無い。
// pay は、貸す人への一件の振込である。
// 失敗：これらと関わりの無い記録を誤って消す。気づくまでほかの操作は続く。消す直前へ戻し、照合の途中でもう一度戻すこともある。
// 戻す前のデータベースも読めないときは、求めを残す前に書いた控えを見て、二人に尋ねる。
// 捨てたもの：取り消し、返金、知らせの控え、貸す人の予定表。誤って消した記録そのものは、戻した先に必ずあるとする。
//
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepBoth --invariants neverTwoPromised answerStays paidOnce → 違反なし。止めたデータベースと、カード会社と銀行の記録の両方に照らす
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepOldOnly --invariants neverTwoPromised answerStays paidOnce → 違反なし。止めたデータベースだけに照らす
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepOutsideOnly --invariants answerStays
//     → 違反。カード会社と銀行の記録だけに照らすと、差額の無い変更が消えたことに気づけない。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepOutsideOnly --invariants neverTwoPromised
//     → 違反。同じ順序で、消えた変更の時間を、別の人にも約束する。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepReopenEarly --invariants neverTwoPromised
//     → 違反。欠けを戻し終える前に再開する。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepReopenEarly --invariants paidOnce
//     → 違反。欠けを戻し終える前に外部への依頼を再開すると、同じ振込を二度頼む。
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepLost --invariants neverTwoPromised answerStays paidOnce → 違反なし。戻す前のデータベースを読めず、控えのある求めをすべて尋ねてから再開する
//   quint verify "復元の後の再開.qnt" --backend=tlc --step=stepLostEarly --invariants neverTwoPromised
//     → 違反。尋ね終える前に再開する。
//   quint test "復元の後の再開.qnt" → 欠けを戻して再開するまでの例
module restore {
  type Plan = { old: bool, outside: bool, waits: bool, asks: bool }
  pure val BOTH: Plan = { old: true, outside: true, waits: true, asks: false }
  // 戻す前のデータベースを読めないときの手順
  pure val LOST: Plan = { old: false, outside: true, waits: true, asks: true }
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
  var asked: Set[str]     // 二人に尋ね終えた求め
  var bank: int           // 銀行が受け付けた振込の回数

  action init = all { db' = Set(), point' = Set(), old' = Set(), broken' = false, open' = true, card' = Set(), told' = Set(), bank' = 0, noted' = Set(), asked' = Set() }
  // 空いていれば受け付ける。
  action accept(x: str): bool = all {
    open, db.intersect(ASKS) == Set(), db' = db.union(Set(x)),
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted.union(Set(x)), asked' = asked,
  }
  // 控えを書いた後、求めを残す前に止まる。
  action noteOnly(x: str): bool = all {
    open, noted' = noted.union(Set(x)), asked' = asked,
    db' = db, point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank,
  }
  action charge(x: str): bool = all {
    open, PAID.contains(x), db.contains(x), card' = card.union(Set(x)),
    db' = db, point' = point, old' = old, broken' = broken, open' = open, told' = told, bank' = bank, noted' = noted, asked' = asked,
  }
  action tell(x: str): bool = all {
    open, db.contains(x), PAID.contains(x) implies card.contains(x), told' = told.union(Set(x)),
    db' = db, point' = point, old' = old, broken' = broken, open' = open, card' = card, bank' = bank, noted' = noted, asked' = asked,
  }
  // 振込を頼むと残してから、一度だけ頼む。
  action transfer = all {
    open, not(db.contains("pay")), db' = db.union(Set("pay")), bank' = bank + 1, noted' = noted, asked' = asked,
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told,
  }
  action mistake = all {
    open, not(broken), broken' = true, point' = db,
    db' = db, old' = old, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, asked' = asked,
  }
  // 受付を止め、消す直前へ戻す。照合の途中で、もう一度戻すこともある。
  action rewind = all {
    broken, db' = point, old' = if (open) db else old, open' = false,
    point' = point, broken' = broken, card' = card, told' = told, bank' = bank, noted' = noted, asked' = Set(),
  }
  def missing(p: Plan): Set[str] =
    (if (p.old) old else Set()).union(if (p.outside) card.union(if (bank > 0) Set("pay") else Set()) else Set()).exclude(db)
  action putBack(p: Plan, x: str): bool = all {
    not(open), missing(p).contains(x), db' = db.union(Set(x)),
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, asked' = asked,
  }
  def unclear: Set[str] = noted.exclude(db).exclude(asked)
  // 二人に尋ねる。成立したと知らされていれば、約束として戻す。
  action ask(p: Plan, x: str): bool = all {
    not(open), p.asks, unclear.contains(x), asked' = asked.union(Set(x)), db' = if (told.contains(x)) db.union(Set(x)) else db,
    point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted,
  }
  action reopen(p: Plan): bool = all {
    not(open), p.waits implies missing(p) == Set(), (p.asks and p.waits) implies unclear == Set(), open' = true, broken' = false,
    db' = db, point' = point, old' = old, card' = card, told' = told, bank' = bank, noted' = noted, asked' = asked,
  }
  action stutter = all { db' = db, point' = point, old' = old, broken' = broken, open' = open, card' = card, told' = told, bank' = bank, noted' = noted, asked' = asked }
  action stepOf(p: Plan): bool = {
    nondet x = Set("a", "b", "c", "pay").oneOf()
    any { all { x != "pay", any { accept(x), noteOnly(x), charge(x), tell(x) } }, transfer, mistake, rewind, putBack(p, x), ask(p, x), reopen(p), stutter }
  }
  action stepBoth = stepOf(BOTH)
  action stepOldOnly = stepOf({ ...BOTH, outside: false })
  action stepOutsideOnly = stepOf({ ...BOTH, old: false })
  action stepReopenEarly = stepOf({ ...BOTH, waits: false })
  action stepLost = stepOf(LOST)
  action stepLostEarly = stepOf({ ...LOST, waits: false })
  action step = stepBoth

  val neverTwoPromised = told.size() <= 1
  val answerStays = open implies told.subseteq(db)
  val paidOnce = bank <= 1

  // 誤って消した後に、差額の無い変更が成立し、振込も頼む。両方を戻してから再開する。
  run restoredAndReopenedTest =
    init.then(mistake).then(accept("c")).then(tell("c")).then(transfer).then(rewind).expect(not(answerStays) or not(open))
      .then(putBack(BOTH, "c")).then(putBack(BOTH, "pay")).then(reopen(BOTH)).expect(answerStays and db == Set("c", "pay"))
  run restoredTwiceTest =
    init.then(mistake).then(accept("a")).then(charge("a")).then(tell("a")).then(rewind).then(putBack(BOTH, "a")).then(rewind)
      .then(putBack(BOTH, "a")).then(reopen(BOTH)).expect(answerStays)
  run reopenTooEarlyTest = init.then(mistake).then(accept("a")).then(rewind).then(reopen(BOTH)).fail()
  run closedWhileIsolatedTest = init.then(mistake).then(accept("a")).then(rewind).then(accept("b")).fail()
  run lostThenAskedTest =
    init.then(mistake).then(accept("c")).then(tell("c")).then(rewind).then(ask(LOST, "c")).then(reopen(LOST)).expect(answerStays and db == Set("c"))
  run notedOnlyTest = init.then(mistake).then(noteOnly("a")).then(rewind).then(ask(LOST, "a")).then(reopen(LOST)).then(accept("b")).expect(db == Set("b"))
}
