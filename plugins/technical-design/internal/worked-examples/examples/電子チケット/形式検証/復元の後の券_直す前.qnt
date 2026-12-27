// 設計の参照先 [記録を失ったとき](../全体.md#記録を失ったとき)。
// 復元の後の券.qnt の手順を、一つずつ変える。w が、変えた手順の名前である。asAgreed は、今の設計と同じに動く。
// 状態と性質の意味は、復元の後の券.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module restore_tickets_before {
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
  // forgets は、欠けたままでも再開する事実の種類である。
  action reopen(forgets: str, oldOpen: bool): bool = all {
    mode == "isolated", not(oldAccepts) or oldOpen, done.exclude(Set(forgets)).forall(k => has(k, db)), mode' = "open", db' = db, restorePoint' = restorePoint, old' = old, oldAccepts' = oldAccepts, keepOutside,
  }
  action stutter = all { db' = db, restorePoint' = restorePoint, old' = old, oldAccepts' = oldAccepts, mode' = mode, keepOutside }
  action plan(w: str): bool = {
    nondet k = KINDS.oneOf()
    any { act(k), lateAct(k), advanceRestorePoint, damage, restore, stopOld, putBack(k), reopen(w, w == "oldStillOpen"), stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")              // 手順を変えない。どの性質も通る
  action stepTake = plan("take")                      // 欠けた譲渡を戻さずに、再開する
  action stepIssue = plan("issue")                    // 欠けた発券を戻さずに、再開する
  action stepEnter = plan("enter")                    // 欠けた湯屋の入場を戻さずに、再開する
  action stepCancel = plan("cancel")                  // 欠けた中止の決定を戻さずに、再開する
  action stepRefund = plan("refund")                  // 欠けた返金の決定を戻さずに、再開する
  action stepOldStillOpen = plan("oldStillOpen")      // 古いほうを止めずに、再開する

  val issuedIsFinal = not(broken.contains("moved"))
  val issuedToReceiver = not(broken.contains("receiver"))
  val usedOnce = not(broken.contains("entered"))
  val refundedOnce = not(broken.contains("refunded"))
  val refundOnlyUnused = not(broken.contains("usedRefund"))
  val noneAfterCancel = not(broken.contains("cancelled"))
}
