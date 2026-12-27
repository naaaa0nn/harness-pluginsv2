// 変更と取り消しが重なるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「変更と取り消しの重なり.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module change_and_cancel_before {
  type State = {
    content: int,          // 予約の中身の番号。1は元、2は変更の後
    cancelled: bool,
    change: str,           // none、asked（同意を待つ）、charging（差額を確かめている）、done、ended
    times: Set[int],       // 押さえている時間。1は元、2は変更の後
    held: bool,            // 差額を待っていると確かめ、まだ送っていない処理がある
    sent: bool,
    charged: bool,
    stopSent: bool,
    stopped: bool,
    stopReply: str,        // none、charged、nothing
    settled: bool,
    duty: bool,            // 差額を返す義務
    cancelRead: Set[{ seen: int, charging: bool, content: int }],     // 取り消しの処理が読んだもの
    cancelledContent: int, // 取り消した人が見ていた中身（検査のためだけに持つ）
    wasEnded: bool,        // 変更が一度終わった（検査のためだけに持つ）
  }
  var s: State
  action init = s' = {
    content: 1, cancelled: false, change: "none", times: Set(1), held: false, sent: false, charged: false, stopSent: false, stopped: false,
    stopReply: "none", settled: false, duty: false, cancelRead: Set(), cancelledContent: 0, wasEnded: false,
  }

  action ask = all { s.change == "none", not(s.cancelled), s' = { ...s, change: "asked", times: s.times.union(Set(2)) } }
  action agree = all { s.change == "asked", s' = { ...s, change: "charging" } }
  action refuse = all { s.change == "asked", s' = { ...s, change: "ended", wasEnded: true, times: s.times.exclude(Set(2)) } }
  action prepare = all { s.change == "charging", s' = { ...s, held: true } }
  action send = all { s.held, s' = { ...s, held: false, sent: true } }
  action charge = all { s.sent, not(s.stopped), s' = { ...s, charged: true } }
  // 差額を待っていれば、中身を替え、元の時間を手放す。終わっていれば、返す義務にする。
  action chargeReply = all { s.charged, s.change != "done", s' = if (s.change == "charging") { ...s, change: "done", content: 2, times: Set(2) } else { ...s, duty: true } }
  action giveUp = all { s.change == "charging", s' = { ...s, change: "ended", wasEnded: true, times: s.times.exclude(Set(2)), stopSent: true } }
  action stop = all { s.stopSent, s' = { ...s, stopped: true, stopReply: if (s.charged) "charged" else "nothing" } }
  action stopReplied = all { s.stopReply != "none", s' = { ...s, settled: true, duty: s.duty or s.stopReply == "charged" } }

  // 画面は、いまの中身か、変わる前の中身を見ている。
  action readCancel(seen: int): bool = all {
    s.cancelRead == Set(), seen <= s.content, s' = { ...s, cancelRead: Set({ seen: seen, charging: s.change == "charging", content: s.content }) },
  }
  action commitCancelWith(charging: bool, content: int, endChange: bool): bool = {
    nondet r = s.cancelRead.oneOf()
    val t = { ...s, cancelRead: Set() }
    s' = if (s.cancelled or charging or r.seen != content) t
         else { ...t, cancelled: true, cancelledContent: r.seen, times: if (endChange) Set() else s.times.exclude(Set(s.content)),
                change: if (endChange and s.change == "asked") "ended" else s.change, wasEnded: s.wasEnded or (endChange and s.change == "asked") }
  }
  // 部屋の行をロックした後に読み直す。取り消すと、待っている変更も一緒に終わる。
  action commitCancel = commitCancelWith(s.change == "charging", s.content, true)
  action stutter = s' = s
  action others = {
    nondet seen = Set(1, 2).oneOf()
    any { ask, agree, refuse, prepare, send, charge, giveUp, stop, stopReplied, readCancel(seen), stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = any { others, chargeReply, commitCancel }

  val waitingTime = if (s.change == "asked" or s.change == "charging") Set(2) else Set()
  val timesMatch = s.times == (if (s.cancelled) Set() else Set(s.content)).union(waitingTime)
  val wholeChange = (s.content == 2) == (s.change == "done")
  val endedStays = s.wasEnded implies s.change == "ended"
  val seenContent = s.cancelled implies s.cancelledContent == s.content
  val noLostDifference = s.settled and s.charged implies s.duty or s.change == "done"

  // 差額を確かめている途中かを、ロックの前に読んだまま使う。
  action cancelAsRead = { nondet r = s.cancelRead.oneOf() commitCancelWith(r.charging, s.content, true) }
  action stepChargingAsRead = any { others, chargeReply, cancelAsRead }
  // 画面が見た中身と、いまの中身を比べない。
  action cancelUnseen = { nondet r = s.cancelRead.oneOf() commitCancelWith(s.change == "charging", r.seen, true) }
  action stepAnyContent = any { others, chargeReply, cancelUnseen }
  // 取り消しても、待っている変更を終わらせない。
  action stepKeepChange = any { others, chargeReply, commitCancelWith(s.change == "charging", s.content, false) }
  // 打ち切った後の答えで、変更を成立させる。
  action replyLate = all { s.charged, s.change != "done", s' = { ...s, change: "done", content: 2, times: Set(2) } }
  action stepLateReply = any { others, replyLate, commitCancel }
  // 中身を替えることと、元の時間を手放すことを、分けて確定する。
  action replyOnly = all { s.charged, s.change != "done", s' = if (s.change == "charging") { ...s, change: "done", content: 2 } else { ...s, duty: true } }
  action releaseLater = all { s.change == "done", s' = { ...s, times: s.times.exclude(Set(1)) } }
  action stepReleaseLater = any { others, replyOnly, releaseLater, commitCancel }
  // 打ち切った後に受け取られていたと分かっても、返す義務を残さない。
  action settleOnly = all { s.stopReply != "none", s' = { ...s, settled: true } }
  action replyIgnored = all { s.charged, s.change == "charging", s' = { ...s, change: "done", content: 2, times: Set(2) } }
  action stepNoDuty = {
    nondet seen = Set(1, 2).oneOf()
    any { ask, agree, refuse, prepare, send, charge, giveUp, stop, settleOnly, replyIgnored, readCancel(seen), commitCancel, stutter }
  }
  // 同意を受け付けた時に、中身を替える。
  action agreeAtOnce = all { s.change == "asked", s' = { ...s, change: "charging", content: 2 } }
  action stepContentAtAgree = any { others, agreeAtOnce, chargeReply, commitCancel }
}
