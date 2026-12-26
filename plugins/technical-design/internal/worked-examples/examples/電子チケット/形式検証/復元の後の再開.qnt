// データベースを過去の時点へ戻した後、定員を超えて売らず、使い終えた1回を二度使わず、入場の記録を失わないか。設計の手順をすべて守る場合。
// 確かめる失敗：ソフトウェアアーキテクチャの FAIL-11 のうち、過去の時点への復元。破れうる業務の決まりと、性質の名前：
//   チケットの購入の業務知識 状態不変条件1「エリアごと、日ごとに売った人数は、定員以下である」 neverOversold
//   入場の精算の業務知識 状態不変条件1「使い終えた回数は、発行した回数以下である」            neverMoreThanIssued
//   オフライン入場の記録の業務連携「許さない状態の組み合わせ」の三つめ                        everyEntryKept
//       入口が入れた入場の記録が、端末にも本部にも無い、ということが無い
//   入場の精算の業務知識「入場の記録」のライフサイクル「登録し、その後は変更も削除もしない」    acknowledgedStaysReceived
//       再開した本部は、受け取ったと返した記録をすべて持つ
//
// 業務の決まりに無く、設計にあるもの：復元できる時点、復元先の隔離、古いデータベースへの書き込みの停止、欠けの照合、再開、受け取りの応答、端末の記録の削除。
// 誤って消してから復元するまでの間も、ほかの操作は成立しうる。照合の途中で、もう一度戻すこともある。
// 復元は新しいデータベースを作るだけなので、止めたつもりの処理が、古いデータベースへ確定することもある。
// 購入の記録の時刻は、確定より先に決まる。時刻が復元できる時点より前で、確定が後の購入も含める。湯屋の入場も同じ形なので、購入だけで試す。
// 捨てたもの：譲渡、発券、名簿の再配布、締め、端末の故障。残りの定員は1人ぶん、湯屋の権利は残り1回、求めと入場は種類ごとに二件までである。
// 誤って消したのは、この三つとは別の記録とする。販売数の記録そのものを消した場合は、気づくまでの間に定員を超えて売れるので、調べない。
// 欠けがもう無いかは、買った人と湯屋に入った人をすべて知る照合元と比べて分かるとした。この照合元は、設計の未決である。
//
//   quint verify "復元の後の再開.qnt" --backend=tlc --invariants neverOversold neverMoreThanIssued everyEntryKept acknowledgedStaysReceived → 違反なし
//   quint test "復元の後の再開.qnt" → 復元から再開まで終わる例と、拒む例
module restore_and_reopen {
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

  // 前件に届く例
  // 三種類とも復元で消え、古いデータベースを止め、すべて戻してから再開する。
  run restoredAndReopenedTest =
    init.then(begin(1)).then(sell(1)).then(admitOnline(1)).then(admitAtGate(1)).then(hand(1)).then(acknowledge(1)).then(damage).then(restore)
      .expect(db == EMPTY and sold == Set(1) and acknowledged == Set(1))
      .then(stopOld).then(putBackSale(1)).then(putBackOnline(1)).then(hand(1)).then(reopen(DESIGN))
      .expect(mode == "open" and db == { sales: Set(1), online: Set(1), gate: Set(1) })
  // 消えた購入を戻す前は、再開できず、売れない。
  run reopenTooEarlyTest = init.then(begin(1)).then(sell(1)).then(damage).then(restore).then(stopOld).then(reopen(DESIGN)).fail()
  run noSaleWhileIsolatedTest = init.then(begin(1)).then(begin(2)).then(sell(1)).then(damage).then(restore).then(sell(2)).fail()
  // 戻した後は、残りが無いので、二人目には売れない。
  run secondBuyerRefusedTest =
    init.then(begin(1)).then(begin(2)).then(sell(1)).then(damage).then(restore).then(stopOld).then(putBackSale(1)).then(reopen(DESIGN)).then(sell(2)).fail()
  // 照合の途中でもう一度戻しても、初めから戻し直して再開できる。
  run restoredTwiceTest =
    init.then(begin(1)).then(sell(1)).then(damage).then(restore).then(stopOld).then(putBackSale(1)).then(restoreAgain).expect(db == EMPTY)
      .then(putBackSale(1)).then(reopen(DESIGN)).expect(db.sales == Set(1))
  // 記録の時刻は復元できる時点より前で、確定は後の購入も、欠けとして見つかり、戻すまで再開できない。
  run timedBeforePointTest =
    init.then(begin(1)).then(advanceRestorePoint).then(sell(1)).then(damage).then(restore).then(stopOld)
      .expect(early == Set(1) and db.sales == Set() and sold == Set(1)).then(reopen(DESIGN)).fail()
  // 復元した後に古いデータベースへ確定した購入も、止めた後に比べるので、戻してから再開する。
  run lateSaleFoundTest =
    init.then(begin(1)).then(damage).then(restore).then(lateSell(1)).then(stopOld).expect(old.sales == Set(1) and db.sales == Set())
      .then(putBackSale(1)).then(reopen(DESIGN)).expect(db.sales == Set(1))
  // 古いデータベースを止める前は再開できず、止めた後は、そこへ確定できない。
  run oldStillOpenTest = init.then(damage).then(restore).then(reopen(DESIGN)).fail()
  run lateSaleRefusedTest = init.then(begin(1)).then(damage).then(restore).then(stopOld).then(lateSell(1)).fail()
}
