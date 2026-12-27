// 使えなかった時間をだれが負うかが決まり、改まる間に、返金の頼み直し、締め、振込の遅れが重なっても、返す額と貸す人に払う額が正しいか。
// 設計の参照先 [締めの前後で売上の差を一度だけ払う](../全体.md#締めの前後で売上の差を一度だけ払う)
// 確かめる決まりと、性質の名前：
//   題材の説明 同じ差を一度だけ動かす、壊れ方の 返金の応答の喪失  neverTooMuch「同じ差を二度動かさない」、exactWhenSettled「差は、必ず返金か請求になる」
//   題材の説明 明細に載せた額                   statedOnce「支払明細に入れた売上は減らさず、増えた分だけを後の月に足す」
//   題材の説明 振込の頼み直し                   hostExact「決まった分だけを一度だけ払う」
//
// 決まることは、人が決めた結果として受け取る。同じ結果を、二つの処理が運んで重なることがある。
// 返金を頼んだ後に答えが失われ、頼み直す。締めが売上を読んでから確定するまでと、振り込むまでに、売上が変わる。
// 答えの無い返金の扱いと、カードに返せない時の振込は、業務の側の検証の結果を受け取る。ここでは、頼めば必ず一度は届くとした。
// 捨てたもの：サービス料、端数、取消料、締める日の時刻、振込の結果が分からない間のこと。
//
//   quint verify "返金の頼み直しと締め.qnt" --backend=tlc --invariants neverTooMuch exactWhenSettled statedOnce hostExact
//   quint test "返金の頼み直しと締め.qnt"
module refund_retry_and_close {
  type Plan = { rechecks: bool, sameKey: bool, subtracts: bool, paysStated: bool }
  pure val CHOSEN: Plan = { rechecks: true, sameKey: true, subtracts: true, paysStated: true }
  pure val PAID = 10
  // moved は、カード会社の側で実際に動いた回数
  type Refund = { amount: int, sent: int, moved: int, done: bool }
  // landed は、口座に入った額
  type Statement = { amount: int, landed: int, sent: bool }
  // 決まることは三つ。host：3の分を貸す人が負う。toOperator：その分を運営が負うと改める。more：2の分を、貸す人が負う。
  pure val JOBS: Set[(str, int)] = Set(("host", 1), ("host", 2), ("toOperator", 1), ("more", 1))
  type Reading = { on: bool, facts: Set[str], refunded: int }
  pure val IDLE: Reading = { on: false, facts: Set(), refunded: 0 }

  var facts: Set[str]                      // 確定した結果
  var reading: (str, int) -> Reading       // 処理が読んだ値。同じ結果を、二つの処理が運ぶことがある
  var refunds: List[Refund]
  var sales: List[int]                     // 売上の答え。番号の順に足し、書き換えない
  var statements: List[Statement]
  var closing: int                         // 締めが読んだ、最後の答えの番号。0 は、締めていない
  var highest: int                         // 締めが載せた売上の、いちばん多い額（検査のためだけに持つ）

  pure def chargeOf(fs: Set[str]): int = PAID - (if (fs.contains("host")) 3 else 0) - (if (fs.contains("more")) 2 else 0)
  pure def salesOf(fs: Set[str]): int = PAID - (if (fs.contains("host") and not(fs.contains("toOperator"))) 3 else 0) - (if (fs.contains("more")) 2 else 0)
  val counted = refunds.foldl(0, (a, r) => a + r.amount)
  val stated = statements.foldl(0, (a, s) => a + s.amount)

  action init = all { facts' = Set(), reading' = JOBS.mapBy(_ => IDLE), refunds' = [], sales' = [PAID], statements' = [], closing' = 0, highest' = 0 }
  action keepClose = all { statements' = statements, closing' = closing, highest' = highest }
  action keepFacts = all { facts' = facts, reading' = reading, sales' = sales }
  action read(j: (str, int)): bool = all {
    not(reading.get(j).on), not(facts.contains(j._1)), j._1 == "toOperator" implies facts.contains("host"),
    reading' = reading.set(j, { on: true, facts: facts, refunded: counted }), facts' = facts, refunds' = refunds, sales' = sales, keepClose,
  }
  // 結果、返す差、売上の答えを、一緒に確定する。すでに同じ結果があれば、何も足さない。
  action commit(p: Plan, j: (str, int)): bool = {
    val known = if (p.rechecks) facts else reading.get(j).facts
    val fs = known.union(Set(j._1))
    val due = PAID - (if (p.rechecks) counted else reading.get(j).refunded) - chargeOf(fs)
    val again = known.contains(j._1)
    all {
      reading.get(j).on, reading' = reading.set(j, IDLE), facts' = facts.union(Set(j._1)),
      refunds' = if (again or due <= 0) refunds else refunds.append({ amount: due, sent: 0, moved: 0, done: false }),
      sales' = if (again) sales else sales.append(salesOf(fs)), keepClose,
    }
  }
  // カード会社に頼む。答えが来るまで、頼み直すことがある。同じ冪等キーなら、動くのは一度だけである。
  action send(p: Plan, i: int): bool = all {
    not(refunds[i].done), refunds[i].sent < 2, keepFacts, keepClose,
    refunds' = refunds.replaceAt(i, { ...refunds[i], sent: refunds[i].sent + 1, moved: if (p.sameKey) 1 else refunds[i].moved + 1 }),
  }
  action hear(i: int): bool = all {
    refunds[i].sent > 0, not(refunds[i].done), refunds' = refunds.replaceAt(i, { ...refunds[i], done: true }), keepFacts, keepClose,
  }
  action closeRead = all {
    closing == 0, statements.length() < 3, closing' = sales.length(), statements' = statements, highest' = highest, keepFacts, refunds' = refunds,
  }
  // 読んだ番号の売上が、前の支払明細までの合計より多ければ、多い分だけを載せる。少なくても、引かない。
  action closeCommit(p: Plan): bool = {
    val now = sales[closing - 1]
    val more = if (p.subtracts) now - stated else now
    all {
      closing > 0, statements' = statements.append({ amount: if (more > 0) more else 0, landed: 0, sent: false }), closing' = 0,
      highest' = if (now > highest) now else highest, keepFacts, refunds' = refunds,
    }
  }
  // 受け付けられた振込。受け付けられない間は、この操作が起きず、その間に売上が変わることがある。
  action pay(p: Plan, i: int): bool = {
    val amount = if (p.paysStated or statements[i].amount == 0) statements[i].amount else sales[sales.length() - 1]
    all {
      not(statements[i].sent), statements' = statements.replaceAt(i, { ...statements[i], sent: true, landed: amount }),
      closing' = closing, highest' = highest, keepFacts, refunds' = refunds,
    }
  }
  action stutter = all { keepFacts, keepClose, refunds' = refunds }
  action stepOf(p: Plan): bool = {
    nondet j = JOBS.oneOf()
    any {
      read(j), commit(p, j), closeRead, closeCommit(p), stutter,
      all { refunds.length() > 0, { nondet i = refunds.indices().oneOf() any { send(p, i), hear(i) } } },
      all { statements.length() > 0, { nondet i = statements.indices().oneOf() pay(p, i) } },
    }
  }
  action step = stepOf(CHOSEN)

  val refunded = refunds.foldl(0, (a, r) => a + r.amount * r.moved)
  val neverTooMuch = refunded <= PAID - chargeOf(facts)
  // すべての返金の答えが届いていれば、返した額は、決まった結果による額とちょうど同じである。
  val exactWhenSettled = refunds.select(r => not(r.done)).length() == 0 implies refunded == PAID - chargeOf(facts)
  // 支払明細の合計は、締めた時の売上のうち、いちばん多い額と同じである。
  val statedOnce = stated == highest
  // すべて振り込めば、口座に入った額は、支払明細に載せた額の合計になる。
  val hostExact = statements.select(s => not(s.sent)).length() == 0 implies statements.foldl(0, (a, s) => a + s.landed) == stated

  // 前件に届く例
  action decide(k: str): bool = read((k, 1)).then(commit(CHOSEN, (k, 1)))
  action closeNow = closeRead.then(closeCommit(CHOSEN))
  // 返金の答えが来ないうちに締めて払い、後から、運営が負うと改まる。増えた分だけを、次の支払明細に載せる。
  run raisedAfterCloseTest =
    init.then(decide("host")).then(send(CHOSEN, 0)).then(closeNow).then(pay(CHOSEN, 0)).then(decide("toOperator")).then(send(CHOSEN, 0)).then(hear(0))
      .then(closeNow).then(pay(CHOSEN, 1)).expect(refunded == 3 and stated == 10 and statements[1].amount == 3 and hostExact)
  // 締めた後に売上が減っても、支払明細は変わらず、次の月にも引かない。
  run loweredAfterCloseTest = init.then(closeNow).then(decide("host")).then(closeNow).expect(stated == 10 and statements[1].amount == 0)
  // 同じ結果を運ぶ二つの処理が、どちらも確定の前に読む。
  run sameResultTwiceTest = init.then(read(("host", 1))).then(read(("host", 2))).then(commit(CHOSEN, ("host", 1))).then(commit(CHOSEN, ("host", 2))).expect(refunds.length() == 1 and sales == [10, 7])
  // 締めが売上を読んだ後、確定する前に、売上が増える。増えた分は、次の締めに入る。
  run changedWhileClosingTest = init.then(decide("host")).then(closeRead).then(decide("toOperator")).then(closeCommit(CHOSEN)).expect(stated == 7).then(closeNow).expect(stated == 10)
}
