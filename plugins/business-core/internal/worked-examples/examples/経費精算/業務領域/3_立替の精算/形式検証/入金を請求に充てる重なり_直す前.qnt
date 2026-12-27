// 一件の入金を、二つの画面から請求に充てても、入金の金額を超えず、同じ操作が二度届いても増えないか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「入金を請求に充てる重なり.qnt」にある。
//
//   quint verify "入金を請求に充てる重なり_直す前.qnt" --backend=tlc --step=stepTotalStale --invariants withinDeposit
//     → 違反。二つの画面が、どちらも3残っていると見て、合わせて3より多く充てた。
//   quint verify "入金を請求に充てる重なり_直す前.qnt" --backend=tlc --step=stepLessOnly --invariants usesItAll
//     → 違反。3の入金を、3の請求に充てられなかった。
//   quint verify "入金を請求に充てる重なり_直す前.qnt" --backend=tlc --step=stepAddsAgain --invariants onlyWhatWasAccepted
//     → 違反。1を充てる操作が二度届き、請求に2が加わった。
module deposits_before {
  // どの決まりを当てるか。
  //   totalFresh  確定する時点の合計が、入金の金額を超えないことを確かめる
  //   equalIsOk   ちょうど使い切ることは受ける
  //   pairOnce    同じ入金を同じ請求に充てた記録がもうあれば、足さずに、先の記録を返す
  type Rule = { totalFresh: bool, equalIsOk: bool, pairOnce: bool }
  pure val ALL: Rule = { totalFresh: true, equalIsOk: true, pairOnce: true }
  pure val DEPOSIT = 3
  pure val CLAIMS: Set[str] = Set("C7", "C8")
  type Order = { claim: str, amount: int, left: int, sent: int }   // sent は、同じ操作が届いた回数
  var applied: str -> int
  var orders: Set[Order]        // 読み終えて、まだ確定していない操作
  var told: str -> int          // 槙野に「充てた」と答えた金額（検査のためだけに持つ）
  var refusedAll: bool          // 使い切る操作を、余っているのに拒んだ（検査のためだけに持つ）
  val total = CLAIMS.fold(0, (a, c) => a + applied.get(c))

  action init = all { applied' = CLAIMS.mapBy(_ => 0), orders' = Set(), told' = CLAIMS.mapBy(_ => 0), refusedAll' = false }
  action look(c: str, n: int): bool = all {
    orders.size() < 2, total < DEPOSIT, n <= DEPOSIT - total,
    orders' = orders.union(Set({ claim: c, amount: n, left: DEPOSIT - total, sent: 0 })), applied' = applied, told' = told, refusedAll' = refusedAll,
  }
  action apply(r: Rule, o: Order): bool = {
    val left = if (r.totalFresh) DEPOSIT - total else o.left
    val again = r.pairOnce and applied.get(o.claim) > 0
    val fits = if (r.equalIsOk) o.amount <= left else o.amount < left
    val ok = fits and not(again)
    all {
      orders.contains(o),
      orders' = if (o.sent == 0) orders.exclude(Set(o)).union(Set({ ...o, sent: 1 })) else orders.exclude(Set(o)),
      applied' = if (ok) applied.set(o.claim, applied.get(o.claim) + o.amount) else applied,
      told' = if (ok and o.sent == 0) told.set(o.claim, told.get(o.claim) + o.amount) else told,
      refusedAll' = (refusedAll or (not(again) and not(fits) and o.amount <= DEPOSIT - total)),
    }
  }
  action done(o: Order): bool = all { orders.contains(o), orders' = orders.exclude(Set(o)), applied' = applied, told' = told, refusedAll' = refusedAll }
  action stutter = all { applied' = applied, orders' = orders, told' = told, refusedAll' = refusedAll }
  action stepBy(r: Rule): bool = any {
    { nondet c = CLAIMS.oneOf() nondet n = Set(1, 2, 3).oneOf() look(c, n) },
    all { orders != Set(), { nondet o = orders.oneOf() apply(r, o) } }, all { orders != Set(), { nondet o = orders.oneOf() done(o) } }, stutter,
  }

  // 読んだ時の残りのまま充てる。
  action stepTotalStale = stepBy({ ...ALL, totalFresh: false })
  // 残りより少ない額だけを受ける。
  action stepLessOnly = stepBy({ ...ALL, equalIsOk: false })
  // 同じ操作がもう一度届いても足す。
  action stepAddsAgain = stepBy({ ...ALL, pairOnce: false })
  action step = stepTotalStale
  val withinDeposit = total <= DEPOSIT
  val onlyWhatWasAccepted = CLAIMS.forall(c => applied.get(c) == told.get(c))
  val usesItAll = not(refusedAll)
}
