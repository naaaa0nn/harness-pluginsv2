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
module restore_before {
  type Rules = {
    salesWait: bool,     // 復元で消えた購入をすべて戻すまで、販売を再開しない
    onlineWait: bool,    // 復元で消えたオンライン入場をすべて戻すまで、本部での入場判定を再開しない
    recordsWait: bool,   // 端末へ受け取ったと返した入場の記録をすべて戻すまで、再開しない
    terminalKeeps: bool, // 端末は、本部が受け取ったと返した後も、入場の記録を残す
  }
  pure val DESIGN: Rules = { salesWait: true, onlineWait: true, recordsWait: true, terminalKeeps: true }
  pure val ITEMS: Set[int] = Set(1, 2)
  // 一つの種類ごとに、同じ形で持つ。sales は成立した購入、online は湯屋の入場、gate は会場の入口の入場の記録である。
  type Db = { sales: Set[int], online: Set[int], gate: Set[int] }
  pure val EMPTY: Db = { sales: Set(), online: Set(), gate: Set() }

  var db: Db                 // 本部のデータベース
  var restorePoint: Db       // 復元できる時点の中身。確定より遅れる
  var mode: str              // open（受け付けている）、damaged（別の記録を誤って消し、まだ受け付けている）、isolated（復元先を隔離している）
  // 本部の外にある事実
  var sold: Set[int]         // 買う人に「売れた」と返した購入
  var admittedOnline: Set[int] // 湯屋で実際に入った人
  var admittedAtGate: Set[int] // 会場の入口で実際に入った人
  var inTerminal: Set[int]   // 入口の端末か媒体に残る、入場の記録
  var acknowledged: Set[int] // 本部が受け取ったと、端末が知っている記録

  pure val CAPACITY: int = 1 // 残りの定員
  pure val USES: int = 1     // 湯屋の権利の、発行した回数

  action init = all {
    db' = EMPTY, restorePoint' = EMPTY, mode' = "open", sold' = Set(), admittedOnline' = Set(), admittedAtGate' = Set(), inTerminal' = Set(), acknowledged' = Set(),
  }
  action keepOutside = all { sold' = sold, admittedOnline' = admittedOnline, admittedAtGate' = admittedAtGate, inTerminal' = inTerminal, acknowledged' = acknowledged }
  val accepting = mode != "isolated"

  // 確定と応答。成立したと返した後で、復元によって消えうる。
  action sell(i: int): bool = all {
    accepting, not(db.sales.contains(i)), db.sales.size() < CAPACITY,
    db' = { ...db, sales: db.sales.union(Set(i)) }, sold' = sold.union(Set(i)), restorePoint' = restorePoint, mode' = mode,
    admittedOnline' = admittedOnline, admittedAtGate' = admittedAtGate, inTerminal' = inTerminal, acknowledged' = acknowledged,
  }
  action admitOnline(i: int): bool = all {
    accepting, not(db.online.contains(i)), db.online.size() < USES,
    db' = { ...db, online: db.online.union(Set(i)) }, admittedOnline' = admittedOnline.union(Set(i)), restorePoint' = restorePoint, mode' = mode,
    sold' = sold, admittedAtGate' = admittedAtGate, inTerminal' = inTerminal, acknowledged' = acknowledged,
  }
  // 会場の入口は、本部が止まっていても入れる。
  action admitAtGate(i: int): bool = all {
    not(admittedAtGate.contains(i)), admittedAtGate' = admittedAtGate.union(Set(i)), inTerminal' = inTerminal.union(Set(i)),
    db' = db, restorePoint' = restorePoint, mode' = mode, sold' = sold, admittedOnline' = admittedOnline, acknowledged' = acknowledged,
  }
  // 端末が記録を渡す。受け取りは、隔離している間も止めない。同じ記録は何度渡しても一件である。
  action hand(i: int): bool = all {
    inTerminal.contains(i), db' = { ...db, gate: db.gate.union(Set(i)) }, restorePoint' = restorePoint, mode' = mode, keepOutside,
  }
  // 受け取ったという応答が、遅れて端末に届く。
  action acknowledge(i: int): bool = all {
    db.gate.contains(i), acknowledged' = acknowledged.union(Set(i)),
    db' = db, restorePoint' = restorePoint, mode' = mode, sold' = sold, admittedOnline' = admittedOnline, admittedAtGate' = admittedAtGate, inTerminal' = inTerminal,
  }
  action eraseFromTerminal(rules: Rules, i: int): bool = all {
    not(rules.terminalKeeps), acknowledged.contains(i), inTerminal.contains(i), inTerminal' = inTerminal.exclude(Set(i)),
    db' = db, restorePoint' = restorePoint, mode' = mode, sold' = sold, admittedOnline' = admittedOnline, admittedAtGate' = admittedAtGate, acknowledged' = acknowledged,
  }

  // 復元できる時点が、遅れて進む。誤って消した後へは進めない。
  action advanceRestorePoint = all { mode == "open", restorePoint' = db, db' = db, mode' = mode, keepOutside }
  action damage = all { mode == "open", mode' = "damaged", db' = db, restorePoint' = restorePoint, keepOutside }
  // 復元点へ戻し、隔離する。照合の途中で止まり、もう一度戻す場合も含む。
  action restore = all { mode != "open", mode' = "isolated", db' = restorePoint, restorePoint' = restorePoint, keepOutside }
  // 照合元と突き合わせ、欠けた購入か、湯屋の入場を一件戻す。会場の入口の記録は、端末から渡し直す。
  action putBackSale(i: int): bool = all {
    mode == "isolated", sold.contains(i), not(db.sales.contains(i)), db' = { ...db, sales: db.sales.union(Set(i)) }, restorePoint' = restorePoint, mode' = mode, keepOutside,
  }
  action putBackOnline(i: int): bool = all {
    mode == "isolated", admittedOnline.contains(i), not(db.online.contains(i)), db' = { ...db, online: db.online.union(Set(i)) }, restorePoint' = restorePoint, mode' = mode, keepOutside,
  }
  action reopen(rules: Rules): bool = all {
    mode == "isolated", mode' = "open",
    rules.salesWait implies sold.subseteq(db.sales),
    rules.onlineWait implies admittedOnline.subseteq(db.online),
    rules.recordsWait implies acknowledged.subseteq(db.gate),
    db' = db, restorePoint' = restorePoint, keepOutside,
  }
  action stutter = all { db' = db, restorePoint' = restorePoint, mode' = mode, keepOutside }

  action stepWith(rules: Rules): bool = {
    nondet i = ITEMS.oneOf()
    any {
      sell(i), admitOnline(i), admitAtGate(i), hand(i), acknowledge(i), eraseFromTerminal(rules, i),
      advanceRestorePoint, damage, restore, putBackSale(i), putBackOnline(i), reopen(rules), stutter,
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
}
