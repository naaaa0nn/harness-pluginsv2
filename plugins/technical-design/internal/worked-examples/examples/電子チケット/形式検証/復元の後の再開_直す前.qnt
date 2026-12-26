// データベースを過去の時点へ戻した後、定員を超えて売らず、使い終えた1回を二度使わず、入場の記録を失わないか。設計の手順か保証を一つ外すと、どの順序で破れるかを示す。
// 状態、操作、捨てたもの、性質の意味は「復元の後の再開.qnt」と同じである。Rules の値を一つずつ変える。
//
//   quint verify "復元の後の再開_直す前.qnt" --backend=tlc --step=stepEraseAfterAck --invariants everyEntryKept
//     → 違反。受け取ったと返した時点で端末から消すと、復元で本部の記録も消え、入場がどこにも残らない。
//   quint verify "復元の後の再開_直す前.qnt" --backend=tlc --step=stepSalesFirst --invariants neverOversold
//     → 違反。消えた購入を戻す前に販売を再開すると、定員を超えて売る。
//   quint verify "復元の後の再開_直す前.qnt" --backend=tlc --step=stepOnlineFirst --invariants neverMoreThanIssued
//     → 違反。消えた入場を戻す前に判定を再開すると、使い終えた1回で、もう一人入れる。
//   quint verify "復元の後の再開_直す前.qnt" --backend=tlc --step=stepRecordsLater --invariants acknowledgedStaysReceived
//     → 違反。端末の記録を渡し直す前に再開すると、端末は渡し終えたと思っているのに、本部に記録が無い。
//   quint verify "復元の後の再開_直す前.qnt" --backend=tlc --step=stepRecordsLater --invariants everyEntryKept
//     → 違反なし。端末が記録を残していれば、入場そのものは失われない。
//   quint verify "復元の後の再開_直す前.qnt" --backend=tlc --step=stepAfterPoint --invariants neverOversold
//     → 違反。記録の時刻が復元点より後の購入だけを比べると、時刻は前で確定が後の購入を見落とし、定員を超えて売る。
//   quint verify "復元の後の再開_直す前.qnt" --backend=tlc --step=stepOldStillOpen --invariants neverOversold
//     → 違反。古いデータベースを止めずに再開すると、残っていた処理がそこへ確定し、復元先でもう一人に売る。
//   quint verify "復元の後の再開_直す前.qnt" --backend=tlc --step=stepOldStillOpen --invariants neverMoreThanIssued
//     → 違反。湯屋の入場も同じで、使い終えた1回で、もう一人入れる。
module restore_before {
  type Rules = {
    salesWait: bool,     // 復元で消えた購入をすべて戻すまで、販売を再開しない
    onlineWait: bool,    // 復元で消えたオンライン入場をすべて戻すまで、本部での入場判定を再開しない
    recordsWait: bool,   // 本部が受け取った入場の記録をすべて戻すまで、再開しない
    terminalKeeps: bool, // 端末は、本部が受け取ったと返した後も、入場の記録を残す
    compareAll: bool,    // 照合元の購入を、記録の時刻で絞らず、すべて復元先と比べる
    oldStopped: bool,    // 古いデータベースへの書き込みを止めてから、再開する
  }
  pure val DESIGN: Rules = { salesWait: true, onlineWait: true, recordsWait: true, terminalKeeps: true, compareAll: true, oldStopped: true }
  pure val ITEMS: Set[int] = Set(1, 2)
  // 一つの種類ごとに、同じ形で持つ。sales は成立した購入、online は湯屋の入場、gate は会場の入口の入場の記録である。
  type Db = { sales: Set[int], online: Set[int], gate: Set[int] }
  pure val EMPTY: Db = { sales: Set(), online: Set(), gate: Set() }

  var db: Db                 // 本部が使うデータベース。復元の後は、復元先
  var restorePoint: Db       // 復元できる時点の中身。確定より遅れる
  var old: Db                // 復元する前に使っていたデータベース。復元しても、中身は残る
  var oldAccepts: bool       // 古いデータベースが、まだ書き込みを受け付ける
  var mode: str              // open（受け付けている）、damaged（別の記録を誤って消し、まだ受け付けている）、isolated（復元先を隔離している）
  var begun: Set[int]        // 処理を始め、記録の時刻が決まった購入。確定はその後になる
  var early: Set[int]        // 記録の時刻が、復元できる時点より前の購入
  // 本部の外にある事実
  var sold: Set[int]         // 買う人に「売れた」と返した購入
  var admittedOnline: Set[int] // 湯屋で実際に入った人
  var admittedAtGate: Set[int] // 会場の入口で実際に入った人
  var inTerminal: Set[int]   // 入口の端末か媒体に残る、入場の記録
  var acknowledged: Set[int] // 本部が受け取ったと、端末が知っている記録

  pure val CAPACITY: int = 1 // 残りの定員
  pure val USES: int = 1     // 湯屋の権利の、発行した回数

  action init = all {
    db' = EMPTY, restorePoint' = EMPTY, old' = EMPTY, oldAccepts' = false, mode' = "open", begun' = Set(), early' = Set(),
    sold' = Set(), admittedOnline' = Set(), admittedAtGate' = Set(), inTerminal' = Set(), acknowledged' = Set(),
  }
  action keepOutside = all { sold' = sold, admittedOnline' = admittedOnline, admittedAtGate' = admittedAtGate, inTerminal' = inTerminal, acknowledged' = acknowledged }
  action keepOld = all { old' = old, oldAccepts' = oldAccepts }
  action keepTimes = all { begun' = begun, early' = early }
  action keepPoint = all { restorePoint' = restorePoint, mode' = mode }
  val accepting = mode != "isolated"

  // 購入の処理を始める。記録の時刻はここで決まり、確定はこの後になる。
  action begin(i: int): bool = all { accepting or oldAccepts, not(begun.contains(i)), begun' = begun.union(Set(i)), early' = early, db' = db, keepPoint, keepOld, keepOutside }
  // 確定と応答。成立したと返した後で、復元によって消えうる。
  action sell(i: int): bool = all {
    accepting, begun.contains(i), not(db.sales.contains(i)), db.sales.size() < CAPACITY,
    db' = { ...db, sales: db.sales.union(Set(i)) }, sold' = sold.union(Set(i)), keepPoint, keepOld, keepTimes,
    admittedOnline' = admittedOnline, admittedAtGate' = admittedAtGate, inTerminal' = inTerminal, acknowledged' = acknowledged,
  }
  action admitOnline(i: int): bool = all {
    accepting, not(db.online.contains(i)), db.online.size() < USES,
    db' = { ...db, online: db.online.union(Set(i)) }, admittedOnline' = admittedOnline.union(Set(i)), keepPoint, keepOld, keepTimes,
    sold' = sold, admittedAtGate' = admittedAtGate, inTerminal' = inTerminal, acknowledged' = acknowledged,
  }
  // 会場の入口は、本部が止まっていても入れる。
  action admitAtGate(i: int): bool = all {
    not(admittedAtGate.contains(i)), admittedAtGate' = admittedAtGate.union(Set(i)), inTerminal' = inTerminal.union(Set(i)),
    db' = db, keepPoint, keepOld, keepTimes, sold' = sold, admittedOnline' = admittedOnline, acknowledged' = acknowledged,
  }
  // 端末が記録を渡す。受け取りは、隔離している間も止めない。同じ記録は何度渡しても一件である。
  action hand(i: int): bool = all { inTerminal.contains(i), db' = { ...db, gate: db.gate.union(Set(i)) }, keepPoint, keepOld, keepTimes, keepOutside }

  // 止めたつもりの本部の処理が、復元した後に、古いデータベースへ確定し、応答を返す。
  action lateSell(i: int): bool = all {
    oldAccepts, begun.contains(i), not(old.sales.contains(i)), old.sales.size() < CAPACITY,
    old' = { ...old, sales: old.sales.union(Set(i)) }, sold' = sold.union(Set(i)), oldAccepts' = oldAccepts, db' = db, keepPoint, keepTimes,
    admittedOnline' = admittedOnline, admittedAtGate' = admittedAtGate, inTerminal' = inTerminal, acknowledged' = acknowledged,
  }
  action lateAdmit(i: int): bool = all {
    oldAccepts, not(old.online.contains(i)), old.online.size() < USES,
    old' = { ...old, online: old.online.union(Set(i)) }, admittedOnline' = admittedOnline.union(Set(i)), oldAccepts' = oldAccepts, db' = db, keepPoint, keepTimes,
    sold' = sold, admittedAtGate' = admittedAtGate, inTerminal' = inTerminal, acknowledged' = acknowledged,
  }
  action lateHand(i: int): bool = all {
    oldAccepts, inTerminal.contains(i), old' = { ...old, gate: old.gate.union(Set(i)) }, oldAccepts' = oldAccepts, db' = db, keepPoint, keepTimes, keepOutside,
  }

  // 受け取ったという応答が、遅れて端末に届く。復元する前に返した応答が、再開した後に届くこともある。
  action acknowledge(i: int): bool = all {
    db.gate.contains(i) or old.gate.contains(i), acknowledged' = acknowledged.union(Set(i)),
    db' = db, keepPoint, keepOld, keepTimes, sold' = sold, admittedOnline' = admittedOnline, admittedAtGate' = admittedAtGate, inTerminal' = inTerminal,
  }
  action eraseFromTerminal(rules: Rules, i: int): bool = all {
    not(rules.terminalKeeps), acknowledged.contains(i), inTerminal.contains(i), inTerminal' = inTerminal.exclude(Set(i)),
    db' = db, keepPoint, keepOld, keepTimes, sold' = sold, admittedOnline' = admittedOnline, admittedAtGate' = admittedAtGate, acknowledged' = acknowledged,
  }

  // 復元できる時点が、遅れて進む。誤って消した後へは進めない。始まっていて確定していない購入は、時刻だけがこの時点より前になる。
  action advanceRestorePoint = all { mode == "open", restorePoint' = db, early' = early.union(begun), begun' = begun, db' = db, mode' = mode, keepOld, keepOutside }
  action damage = all { mode == "open", mode' = "damaged", db' = db, restorePoint' = restorePoint, keepOld, keepTimes, keepOutside }
  // 復元点の中身で新しいデータベースを作り、隔離する。それまで使っていたデータベースは、止めるまで書き込みを受け付ける。
  action restore = all { mode == "damaged", mode' = "isolated", old' = db, oldAccepts' = true, db' = restorePoint, restorePoint' = restorePoint, keepTimes, keepOutside }
  // 照合の途中で止まり、もう一度戻す。
  action restoreAgain = all { mode == "isolated", db' = restorePoint, keepPoint, keepOld, keepTimes, keepOutside }
  action stopOld = all { mode == "isolated", oldAccepts, oldAccepts' = false, old' = old, db' = db, keepPoint, keepTimes, keepOutside }
  // 照合元と突き合わせ、欠けた購入か、湯屋の入場を一件戻す。会場の入口の記録は、端末から渡し直す。
  action putBackSale(i: int): bool = all {
    mode == "isolated", sold.contains(i), not(db.sales.contains(i)), db' = { ...db, sales: db.sales.union(Set(i)) }, keepPoint, keepOld, keepTimes, keepOutside,
  }
  action putBackOnline(i: int): bool = all {
    mode == "isolated", admittedOnline.contains(i), not(db.online.contains(i)), db' = { ...db, online: db.online.union(Set(i)) }, keepPoint, keepOld, keepTimes, keepOutside,
  }
  action reopen(rules: Rules): bool = all {
    mode == "isolated", mode' = "open",
    rules.oldStopped implies not(oldAccepts),
    rules.salesWait implies (if (rules.compareAll) sold else sold.exclude(early)).subseteq(db.sales),
    rules.onlineWait implies admittedOnline.subseteq(db.online),
    rules.recordsWait implies acknowledged.union(old.gate).subseteq(db.gate),
    db' = db, restorePoint' = restorePoint, keepOld, keepTimes, keepOutside,
  }
  action stutter = all { db' = db, keepPoint, keepOld, keepTimes, keepOutside }

  action stepWith(rules: Rules): bool = {
    nondet i = ITEMS.oneOf()
    any {
      begin(i), sell(i), admitOnline(i), admitAtGate(i), hand(i), acknowledge(i), eraseFromTerminal(rules, i), lateSell(i), lateAdmit(i), lateHand(i),
      advanceRestorePoint, damage, restore, restoreAgain, stopOld, putBackSale(i), putBackOnline(i), reopen(rules), stutter,
    }
  }
  action step = stepWith(DESIGN)

  val neverOversold = sold.size() <= CAPACITY
  val neverMoreThanIssued = admittedOnline.size() <= USES
  val everyEntryKept = admittedAtGate.forall(i => inTerminal.contains(i) or db.gate.contains(i))
  val acknowledgedStaysReceived = mode == "open" implies acknowledged.subseteq(db.gate)

  action stepEraseAfterAck = stepWith({ ...DESIGN, terminalKeeps: false })
  action stepSalesFirst = stepWith({ ...DESIGN, salesWait: false })
  action stepOnlineFirst = stepWith({ ...DESIGN, onlineWait: false })
  action stepRecordsLater = stepWith({ ...DESIGN, recordsWait: false })
  action stepAfterPoint = stepWith({ ...DESIGN, compareAll: false })
  action stepOldStillOpen = stepWith({ ...DESIGN, oldStopped: false })
}
