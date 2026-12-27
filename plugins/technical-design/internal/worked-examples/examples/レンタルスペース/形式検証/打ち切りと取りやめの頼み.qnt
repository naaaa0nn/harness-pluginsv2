// 代金を待つのを打ち切った後、遅れた代金の頼みと、取りやめの頼みが、どの順でカード会社に届いても、受け取った代金を返せるか。
// 設計の参照先 [代金が分かるまで進め方を決める](../機能/予約の受付と成立.md#代金が分かるまで進め方を決める)
// 確かめる決まりと、性質の名前：
//   題材の説明 代金の行き先、壊れ方の 打ち切り後の受け取り、カード会社の冪等キーと取りやめ  noSilentCharge、closedStays、bookedIsPaid
//
//   noSilentCharge  取りやめの答えを受け取った後は、受け取られた代金に、必ず返す義務がある。後から受け取られることも無い。
//
// 代金の頼みは、打ち切る前に送る。送る前に止まった処理が、打ち切りの後に送ることもある。同じ頼みは、何度でも、どの順でも届く。
// カード会社は、取りやめを受け付けた冪等キーの代金を、後から受け取らない（カード会社の冪等キーと取りやめ）。
// 捨てたもの：金額、枠、返金そのもの。答えは、いつか届くとは限らない。
//
//   quint verify "打ち切りと取りやめの頼み.qnt" --backend=tlc --invariants noSilentCharge closedStays bookedIsPaid
//   quint test "打ち切りと取りやめの頼み.qnt"
module give_up_and_stop {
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
  action step = any { prepare, send, charge, chargeReply, giveUp, stop, stopReplied, stutter }

  val noSilentCharge = s.settled and s.charged implies s.duty
  val closedStays = s.everClosed implies s.status == "closed"
  val bookedIsPaid = s.status == "booked" implies s.charged and not(s.duty)

  // 前件に届く例
  // 打ち切った後に、受け取られていたと分かる（打ち切り後の受け取り）。
  run chargedBeforeStopTest = init.then(prepare).then(send).then(giveUp).then(charge).then(stop).then(stopReplied).expect(s.duty)
  // 止まっていた処理が、取りやめの後に送る。カード会社は受け取らない。
  run sentAfterStopTest = init.then(prepare).then(giveUp).then(stop).then(stopReplied).then(send).then(charge.fail())
  // 打ち切る前に答えが届く。
  run paidInTimeTest = init.then(prepare).then(send).then(charge).then(chargeReply).expect(s.status == "booked")
}
