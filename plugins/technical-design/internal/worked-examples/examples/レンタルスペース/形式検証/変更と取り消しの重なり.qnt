// 変更の差額を確かめている間に、取り消し、打ち切り、遅れた代金の答えが重なっても、予約の中身が一つに決まり、時間も差額も残らないか。
// 設計の参照先 [元の予約を変えずに待つ](../機能/予約の受付と成立.md#元の予約を変えずに待つ)
// 確かめる決まりと、性質の名前：
//   題材の説明 変更の成立、壊れ方の 変更の差額の待ち  timesMatch、wholeChange、endedStays、seenContent
//   題材の説明 代金の行き先                     noLostDifference
//
//   timesMatch        押さえている時間が、予約の中身と、待っている変更の時間の合計と同じである
//   noLostDifference  受け取られた差額には、成立した変更か、返す義務がある（取りやめの答えを受け取った後）
//
// 取り消しの求めは、画面が見た中身の番号を持って届く。読む一歩と確定する一歩に分け、間にほかの操作が入る。同じ求めが、何度でも届く。
// 差額の頼みは、送る前に止まった処理が、打ち切りの後に送ることもある。取りやめを受け付けた後の頼みは、カード会社が受け取らない（カード会社の冪等キーと取りやめ）。
// 捨てたもの：取消料、枠、差額の無い変更。変更は一度だけである。
//
//   quint verify "変更と取り消しの重なり.qnt" --backend=tlc --invariants timesMatch wholeChange endedStays seenContent noLostDifference
//   quint test "変更と取り消しの重なり.qnt"
module change_and_cancel {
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
  action step = any { others, chargeReply, commitCancel }

  val waitingTime = if (s.change == "asked" or s.change == "charging") Set(2) else Set()
  val timesMatch = s.times == (if (s.cancelled) Set() else Set(s.content)).union(waitingTime)
  val wholeChange = (s.content == 2) == (s.change == "done")
  val endedStays = s.wasEnded implies s.change == "ended"
  val seenContent = s.cancelled implies s.cancelledContent == s.content
  val noLostDifference = s.settled and s.charged implies s.duty or s.change == "done"

  // 前件に届く例
  // 差額を確かめ始める前に読んだ取り消しは、受け付けない。
  run cancelReadBeforeAgreeTest = init.then(ask).then(readCancel(1)).then(agree).then(commitCancel).expect(not(s.cancelled))
  // 変更が成立した後に、前の中身を見た取り消しが届く。
  run oldContentTest = init.then(ask).then(agree).then(prepare).then(send).then(charge).then(readCancel(1)).then(chargeReply).then(commitCancel).expect(not(s.cancelled) and s.content == 2)
  // 打ち切った後に、差額を受け取られていたと分かる（変更の差額の待ち）。
  run chargedAfterGiveUpTest = init.then(ask).then(agree).then(prepare).then(send).then(giveUp).then(charge).then(stop).then(stopReplied).expect(s.duty and s.content == 1)
  // 変更の返事を待つ間に取り消す。変更も一緒に終わる。
  run cancelWhileAskedTest = init.then(ask).then(readCancel(1)).then(commitCancel).expect(s.cancelled and s.times == Set())
}
