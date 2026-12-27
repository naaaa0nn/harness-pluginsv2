// 打ち切りと、遅れた代金の頼みが行き違うとき、条件を一つずつ外すと何が起きるか。
// 設計の参照先 [代金が分かるまで進め方を決める](../機能/予約の受付と成立.md#代金が分かるまで進め方を決める)
// 性質、前提、捨てたものは「打ち切りと取りやめの頼み.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module give_up_and_stop_before {
  type State = {
    status: str,          // waiting、booked、closed
    held: bool,           // 代金を待っていると確かめ、まだ送っていない処理がある
    sent: bool,           // 代金の頼みが、カード会社に向かっている
    stopSent: bool,       // 取りやめの頼みが、カード会社に向かっている
    charged: bool,        // カード会社が代金を受け取った
    stopped: bool,        // カード会社が取りやめを受け付けた
    stopReply: str,       // 取りやめへの答え。none、charged、nothing
    settled: bool,        // 運営が、取りやめへの答えを受け取った
    duty: bool,           // 返す義務がある
    everClosed: bool,     // 一度でも打ち切った（検査のためだけに持つ）
  }
  var s: State
  action init = s' = { status: "waiting", held: false, sent: false, stopSent: false, charged: false, stopped: false, stopReply: "none", settled: false, duty: false, everClosed: false }

  action prepare = all { s.status == "waiting", s' = { ...s, held: true } }
  action send = all { s.held, s' = { ...s, held: false, sent: true } }
  action charge = all { s.sent, not(s.stopped), s' = { ...s, charged: true } }
  action chargeReply = all { s.charged, s.status != "booked", s' = if (s.status == "waiting") { ...s, status: "booked" } else { ...s, duty: true } }
  action giveUp = all { s.status == "waiting", s' = { ...s, status: "closed", stopSent: true, everClosed: true } }
  action stop = all { s.stopSent, s' = { ...s, stopped: true, stopReply: if (s.charged) "charged" else "nothing" } }
  action stopReplied = all { s.stopReply != "none", s' = { ...s, settled: true, duty: s.duty or s.stopReply == "charged" } }
  action stutter = s' = s
  action step = stepAsAgreed
  action stepAsAgreed = any { prepare, send, charge, chargeReply, giveUp, stop, stopReplied, stutter }

  val noSilentCharge = s.settled and s.charged implies s.duty
  val closedStays = s.everClosed implies s.status == "closed"
  val bookedIsPaid = s.status == "booked" implies s.charged and not(s.duty)

  // 取りやめを頼まず、受け取られたかを尋ねるだけにする。
  action askOnly = all { s.stopSent, s' = { ...s, stopReply: if (s.charged) "charged" else "nothing" } }
  action stepAskOnly = any { prepare, send, charge, chargeReply, giveUp, askOnly, stopReplied, stutter }
  // 取りやめの頼みに、やめる代金の冪等キーを書かない。カード会社は、どの代金を止めるかが分からない。
  action chargeAnyway = all { s.sent, s' = { ...s, charged: true } }
  action stepStopWithoutKey = any { prepare, send, chargeAnyway, chargeReply, giveUp, stop, stopReplied, stutter }
  // 取りやめへの答えで、受け取られていたと分かっても、返す義務を残さない。
  action settleOnly = all { s.stopReply != "none", s' = { ...s, settled: true } }
  action stepNoDuty = any { prepare, send, charge, chargeReply, giveUp, stop, settleOnly, stutter }
  // 打ち切った後に受け取れていたと分かったら、成立に戻す。
  action bookLate = all { s.charged, s.status != "booked", s' = { ...s, status: "booked" } }
  action stepBookLate = any { prepare, send, charge, bookLate, giveUp, stop, stopReplied, stutter }
  // 代金を頼んだ時に、成立と答える。
  action bookUnpaid = all { s.sent, s.status == "waiting", s' = { ...s, status: "booked" } }
  action stepBookUnpaid = any { prepare, send, charge, bookUnpaid, chargeReply, giveUp, stop, stopReplied, stutter }
}
