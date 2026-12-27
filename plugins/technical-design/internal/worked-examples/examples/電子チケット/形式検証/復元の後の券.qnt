// データベースを過去の時点へ戻した後、譲渡、発券、湯屋の入場、中止、返金の記録が欠けて、前に決めたことと違うことをしないか。
// 確かめる手順：ソフトウェアアーキテクチャの FAIL-10 に続く復元。購入と、会場の入口の記録は、復元の後の再開.qnt で調べる。
//
//   issuedIsFinal      発券した後に、券の持ち主が替わらない
//   issuedToReceiver   受け取った人がいれば、その人の名で発券する
//   usedOnce           1回の権利で、二度は入れない
//   refundedOnce       同じ券の代金を返すと、二度は決めない
//   refundOnlyUnused   使われた券の代金を、返すと決めない
//   noneAfterCancel    中止を決めた後に、譲らず、発券せず、入れない
//
// 券は一枚、権利は湯屋の1回である。外にある事実は、成立したと返したことのすべてで、復元しても消えない。
// 照合元がこの事実をすべて持ち、欠けがもう無いと分かることを前提にする。その照合元は、設計の未決である。
//
//   quint verify "復元の後の券.qnt" --backend=tlc --invariants issuedIsFinal issuedToReceiver usedOnce refundedOnce refundOnlyUnused noneAfterCancel → 違反なし
//   quint test "復元の後の券.qnt"
module restore_tickets {
  type Db = { holder: str, issued: bool, used: bool, cancelled: bool, refunded: bool }
  pure val EMPTY: Db = { holder: "a", issued: false, used: false, cancelled: false, refunded: false }
  pure val KINDS: Set[str] = Set("take", "issue", "enter", "cancel", "refund")

  var db: Db
  var restorePoint: Db
  var old: Db               // 復元する前に使っていたデータベース
  var oldAccepts: bool
  var mode: str             // open、damaged（別の記録を誤って消し、まだ受け付けている）、isolated（復元先を隔離している）
  // 本部の外にある事実
  var done: Set[str]        // 成立したと返したこと
  var issuedTo: str         // 発券した時の持ち主。発券していなければ ""
  var broken: Set[str]      // 前に決めたことと違うことをした（検査のためだけに持つ）

  action init = all { db' = EMPTY, restorePoint' = EMPTY, old' = EMPTY, oldAccepts' = false, mode' = "open", done' = Set(), issuedTo' = "", broken' = Set() }

  // その操作ができるか。どれも、使っているデータベースの、いまの行で判定する。
  pure def allowed(k: str, d: Db): bool =
    if (k == "take") d.holder == "a" and not(d.issued) and not(d.cancelled)
    else if (k == "issue") not(d.issued) and not(d.cancelled)
    else if (k == "enter") d.issued and not(d.used) and not(d.cancelled)
    else if (k == "cancel") not(d.cancelled)
    else d.cancelled and not(d.used) and not(d.refunded)
  pure def after(k: str, d: Db): Db =
    if (k == "take") { ...d, holder: "b" } else if (k == "issue") { ...d, issued: true } else if (k == "enter") { ...d, used: true }
    else if (k == "cancel") { ...d, cancelled: true } else { ...d, refunded: true }
  pure def has(k: str, d: Db): bool =
    if (k == "take") d.holder == "b" else if (k == "issue") d.issued else if (k == "enter") d.used else if (k == "cancel") d.cancelled else d.refunded

  // 成立したことを、外に返す。前に返したことと食い違えば、broken に残す。
  action answer(k: str, d: Db): bool = all {
    done' = done.union(Set(k)), issuedTo' = if (k == "issue" and issuedTo == "") d.holder else issuedTo,
    broken' = broken.union(Set("moved", "entered", "refunded", "usedRefund", "cancelled", "receiver").filter(b => or {
      b == "moved" and ((k == "take" and issuedTo != "") or (k == "issue" and issuedTo != "" and issuedTo != d.holder)),
      b == "receiver" and k == "issue" and done.contains("take") and d.holder != "b",
      b == "entered" and k == "enter" and done.contains("enter"),
      b == "refunded" and k == "refund" and done.contains("refund"),
      b == "usedRefund" and k == "refund" and done.contains("enter"),
      b == "cancelled" and Set("take", "issue", "enter").contains(k) and done.contains("cancel"),
    })),
  }
  action keepOutside = all { done' = done, issuedTo' = issuedTo, broken' = broken }

  action act(k: str): bool = all { mode != "isolated", allowed(k, db), db' = after(k, db), answer(k, db), restorePoint' = restorePoint, old' = old, oldAccepts' = oldAccepts, mode' = mode }
  // 止めたつもりの処理が、古いデータベースへ確定する。
  action lateAct(k: str): bool = all { oldAccepts, allowed(k, old), old' = after(k, old), answer(k, old), db' = db, restorePoint' = restorePoint, oldAccepts' = oldAccepts, mode' = mode }
  action advanceRestorePoint = all { mode == "open", restorePoint' = db, db' = db, old' = old, oldAccepts' = oldAccepts, mode' = mode, keepOutside }
  action damage = all { mode == "open", mode' = "damaged", db' = db, restorePoint' = restorePoint, old' = old, oldAccepts' = oldAccepts, keepOutside }
  action restore = all { mode == "damaged", mode' = "isolated", old' = db, oldAccepts' = true, db' = restorePoint, restorePoint' = restorePoint, keepOutside }
  action stopOld = all { mode == "isolated", oldAccepts, oldAccepts' = false, old' = old, db' = db, restorePoint' = restorePoint, mode' = mode, keepOutside }
  // 照合元と突き合わせ、欠けた事実を一つ戻す。
  action putBack(k: str): bool = all { mode == "isolated", done.contains(k), not(has(k, db)), db' = after(k, db), restorePoint' = restorePoint, old' = old, oldAccepts' = oldAccepts, mode' = mode, keepOutside }
  action reopen = all {
    mode == "isolated", not(oldAccepts), done.forall(k => has(k, db)), mode' = "open", db' = db, restorePoint' = restorePoint, old' = old, oldAccepts' = oldAccepts, keepOutside,
  }
  action stutter = all { db' = db, restorePoint' = restorePoint, old' = old, oldAccepts' = oldAccepts, mode' = mode, keepOutside }
  action step = {
    nondet k = KINDS.oneOf()
    any { act(k), lateAct(k), advanceRestorePoint, damage, restore, stopOld, putBack(k), reopen, stutter }
  }

  val issuedIsFinal = not(broken.contains("moved"))
  val issuedToReceiver = not(broken.contains("receiver"))
  val usedOnce = not(broken.contains("entered"))
  val refundedOnce = not(broken.contains("refunded"))
  val refundOnlyUnused = not(broken.contains("usedRefund"))
  val noneAfterCancel = not(broken.contains("cancelled"))

  // 正常に終わった例：譲渡と発券が復元で消え、戻してから再開する。
  run putBackAndReopenTest = init.then(act("take")).then(act("issue")).then(damage).then(restore).then(stopOld).then(putBack("take")).then(putBack("issue")).then(reopen).expect(db.holder == "b" and db.issued)
  // 場面に届いた例：返金と中止が消えたまま、再開しようとする。
  run refundMissingTest = init.then(act("cancel")).then(act("refund")).then(damage).then(restore).then(stopOld).then(putBack("cancel")).then(reopen).fail()
  // 場面に届いた例：復元の後に、古いほうへ中止が確定する。戻してから再開する。
  run lateCancelTest = init.then(damage).then(restore).then(lateAct("cancel")).then(stopOld).then(reopen).fail()
}
