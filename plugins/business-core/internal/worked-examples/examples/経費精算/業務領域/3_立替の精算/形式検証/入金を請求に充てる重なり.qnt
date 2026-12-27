// 一件の入金を、二つの画面から請求に充てても、入金の金額を超えず、同じ操作が二度届いても増えないか。
// 確かめる決まりと、性質の名前：
//   業務知識 状態不変条件1「一件の入金から充てた合計は、入金の金額を超えない」   withinDeposit
//   業務知識「入金を請求に充てる」 充てたと答えた金額だけが、請求に加わる         onlyWhatWasAccepted
//   業務知識「充てた記録」の同一性「入金と請求の組につき一件」                     onceEachPair
//
// 充てることを、読む一歩と確定する一歩に分けた。応答が届かずに、同じ操作がもう一度届くこともある。
// 入金は3。請求は二つで、充てる額は1から3のどれか。請求の金額を超えることは拒まないので、請求の金額は置かない。
//
//   quint verify "入金を請求に充てる重なり.qnt" --backend=tlc --invariants withinDeposit onlyWhatWasAccepted usesItAll → 違反なし
//   quint test "入金を請求に充てる重なり.qnt" → 重なりが起きる例
module deposits {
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

  action step = stepBy(ALL)
  val withinDeposit = total <= DEPOSIT
  val onlyWhatWasAccepted = CLAIMS.forall(c => applied.get(c) == told.get(c))
  val usesItAll = not(refusedAll)

  // 二つの請求に、同時に充てる。先の一件だけが成り立つ。
  run bothTest = init.then(look("C7", 3)).then(look("C8", 1)).then(apply(ALL, { claim: "C7", amount: 3, left: 3, sent: 0 }))
    .then(apply(ALL, { claim: "C8", amount: 1, left: 3, sent: 0 })).expect(applied.get("C7") == 3 and applied.get("C8") == 0)
  // 同じ操作が二度届く。
  run sentTwiceTest = init.then(look("C8", 1)).then(apply(ALL, { claim: "C8", amount: 1, left: 3, sent: 0 }))
    .then(apply(ALL, { claim: "C8", amount: 1, left: 3, sent: 1 })).expect(applied.get("C8") == 1)
}
