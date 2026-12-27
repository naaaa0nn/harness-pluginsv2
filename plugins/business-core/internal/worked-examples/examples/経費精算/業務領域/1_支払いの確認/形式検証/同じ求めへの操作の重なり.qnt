// 同じ求めを、二つの画面で認めるか認めないと決める間に、領収書が出ても、支払いは一件で、金額は合うか。
// 確かめる決まりと、性質の名前：
//   業務知識「領収書を出せない支払いを認めるかを決める」、「求めた支払いの領収書を出す」   onePayment、endStays、moneyFollows
//   業務知識 同じ行為の拒否条件「槙野が見た後に、求めの状態が変わった」                     answersWhatWasSeen
//
// どの操作も、読む一歩と、確定する一歩に分けた。確定した後、応答が届かずに同じ操作がもう一度届くこともある。
// 認めた額は1か2、領収書の額は1か2とした。求めは一件、領収書は一枚。槙野の画面は二つ。答えた回数は四回まで。
//
//   quint verify "同じ求めへの操作の重なり.qnt" --backend=tlc --invariants onePayment endStays moneyFollows answersWhatWasSeen → 違反なし
//   quint test "同じ求めへの操作の重なり.qnt" → 重なりが起きる例
module one_request {
  // どの決まりを当てるか。
  //   comparesState  槙野の答えを、見た状態と、確定する時点の状態が同じ時だけ受ける
  //   stopsAtEnd     領収書がそろって終わった求めには、答えを受けない
  //   reusesPayment  前の出金伝票の支払いがあれば、同じ支払いに結び付ける
  //   zeroWhenDeclined 認めないと決めたら、支払いを0円にする
  type Rule = { comparesState: bool, stopsAtEnd: bool, reusesPayment: bool, zeroWhenDeclined: bool }
  pure val ALL: Rule = { comparesState: true, stopsAtEnd: true, reusesPayment: true, zeroWhenDeclined: true }
  // state  waiting（認めるかを待っている）| accepted | declined | receipt（領収書がそろった）
  // turn   何度目の答えか。payments 支払いの件数。amount 支払いの金額の合計。0は「払っていない」
  type Facts = { state: str, turn: int, payments: int, amount: int, slip: int, paper: int }
  type Seen = { on: bool, state: str, turn: int }
  pure val SCREENS: Set[str] = Set("PC", "電話")
  pure val NOT_SEEN: Seen = { on: false, state: "", turn: 0 }
  var f: Facts
  var seen: str -> Seen
  var ended: bool        // 領収書がそろったことがある（検査のためだけに持つ）
  var blind: bool        // 見ていない状態に答えが当たった（検査のためだけに持つ）

  action init = all {
    f' = { state: "waiting", turn: 0, payments: 0, amount: 0, slip: 0, paper: 0 },
    seen' = SCREENS.mapBy(_ => NOT_SEEN), ended' = false, blind' = false,
  }
  action look(s: str): bool = all {
    not(seen.get(s).on), f.turn < 4, seen' = seen.set(s, { on: true, state: f.state, turn: f.turn }), f' = f, ended' = ended, blind' = blind,
  }
  pure def due(x: Facts): int = if (x.paper > 0) x.paper else if (x.state == "accepted") x.slip else 0
  // 槙野の答え。a が正なら、その額まで認める。0 なら、認めないと決める。
  action answer(r: Rule, s: str, a: int): bool = {
    val v = seen.get(s)
    val stale = v.turn != f.turn
    val okState = if (a > 0) f.state != "accepted" else f.state != "declined"
    val ok = and { r.comparesState implies not(stale), r.stopsAtEnd implies f.state != "receipt", r.comparesState implies okState }
    val made = if (a == 0) f.payments else if (r.reusesPayment and f.payments > 0) f.payments else f.payments + 1
    val money = if (a > 0) (if (r.reusesPayment) a else f.amount + a) else if (r.zeroWhenDeclined) 0 else f.amount
    all {
      v.on, f.turn < 4, seen' = seen.set(s, NOT_SEEN),
      f' = if (ok) { ...f, state: if (a > 0) "accepted" else "declined", turn: f.turn + 1, payments: made, amount: money, slip: a } else f,
      ended' = ended, blind' = (blind or (ok and stale)),
    }
  }
  // 相良が、求めの領収書を出す。求めがもう終わっていれば、結び付けない。
  action receipt(r: Rule, n: int): bool = all {
    f.state != "receipt", f.paper == 0,
    f' = { ...f, state: "receipt", turn: f.turn + 1, paper: n, amount: if (r.reusesPayment) n else f.amount + n,
      payments: if (r.reusesPayment and f.payments > 0) f.payments else f.payments + 1 },
    seen' = seen, ended' = true, blind' = blind,
  }
  // 応答が届かず、同じ内容の答えがもう一度届く。見た状態は、初めに送った時のままである。
  action sendAgain(s: str, t: str): bool = all {
    s != t, seen.get(s).on, not(seen.get(t).on), seen' = seen.set(t, seen.get(s)), f' = f, ended' = ended, blind' = blind,
  }
  action stutter = all { f' = f, seen' = seen, ended' = ended, blind' = blind }
  action stepBy(r: Rule): bool = any {
    { nondet s = SCREENS.oneOf() look(s) },
    { nondet s = SCREENS.oneOf() nondet a = Set(0, 1, 2).oneOf() answer(r, s, a) },
    { nondet n = Set(1, 2).oneOf() receipt(r, n) },
    { nondet s = SCREENS.oneOf() nondet t = SCREENS.oneOf() sendAgain(s, t) }, stutter,
  }

  action step = stepBy(ALL)
  val onePayment = f.payments <= 1
  val endStays = ended implies f.state == "receipt"
  val moneyFollows = f.amount == due(f)
  val answersWhatWasSeen = not(blind)

  // 二つの画面が同じ求めを認める。一件だけになる。
  run acceptedTwiceTest = init.then(look("PC")).then(look("電話")).then(answer(ALL, "PC", 2)).then(answer(ALL, "電話", 2)).expect(f.payments == 1 and f.amount == 2)
  // 認める間に、領収書がそろう。
  run receiptWhileAcceptingTest = init.then(look("PC")).then(receipt(ALL, 2)).then(answer(ALL, "PC", 1)).expect(f.state == "receipt" and f.amount == 2)
  // 認めないと決める間に、別の画面で認めた。拒み、見直せば変えられる。
  run declineWhileAcceptingTest = init.then(look("PC")).then(look("電話")).then(answer(ALL, "PC", 2)).then(answer(ALL, "電話", 0)).expect(f.state == "accepted")
    .then(look("電話")).then(answer(ALL, "電話", 0)).expect(f.amount == 0 and f.payments == 1)
  // 認めないと決めた後の領収書は、同じ支払いの金額を戻す。
  run declinedThenReceiptTest = init.then(look("PC")).then(answer(ALL, "PC", 2)).then(look("PC")).then(answer(ALL, "PC", 0)).then(receipt(ALL, 1))
    .expect(f.payments == 1 and f.amount == 1)
}
