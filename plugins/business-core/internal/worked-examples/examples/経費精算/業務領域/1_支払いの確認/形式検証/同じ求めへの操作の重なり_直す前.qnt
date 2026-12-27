// 同じ求めを、二つの画面で認めるか認めないと決める間に、領収書が出ても、支払いは一件で、金額は合うか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「同じ求めへの操作の重なり.qnt」にある。
//
//   quint verify "同じ求めへの操作の重なり_直す前.qnt" --backend=tlc --step=stepNotCompared --invariants answersWhatWasSeen
//     → 違反。待っている求めを見て押した「認めない」が、別の画面で先に認めた答えを取り消した。
//   quint verify "同じ求めへの操作の重なり_直す前.qnt" --backend=tlc --step=stepAfterEnd --invariants endStays
//     → 違反。相良が領収書を出した後に、待っていると見たままの「認める」が当たり、終わった求めが「認めた」に戻った。
//   quint verify "同じ求めへの操作の重なり_直す前.qnt" --backend=tlc --step=stepNewPayment --invariants onePayment
//     → 違反。認めた本に領収書が見つかると、支払いが二件になった。
//   quint verify "同じ求めへの操作の重なり_直す前.qnt" --backend=tlc --step=stepKeepsAmount --invariants moneyFollows
//     → 違反。認めた後に「認めない」に変えたのに、支払いの金額が残った。
module one_request_before {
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

  // 見た後に状態が変わっていても、答えを受ける。
  action stepNotCompared = stepBy({ ...ALL, comparesState: false })
  // 領収書がそろった後も、答えを受ける。見た状態との比べも一緒に外した。片方だけなら、もう片方が防ぐ。
  action stepAfterEnd = stepBy({ ...ALL, stopsAtEnd: false, comparesState: false })
  // 認め直しと領収書を、いつも新しい支払いにする。
  action stepNewPayment = stepBy({ ...ALL, reusesPayment: false })
  // 認めないと決めても、支払いの金額を残す。
  action stepKeepsAmount = stepBy({ ...ALL, zeroWhenDeclined: false })
  action step = stepNotCompared
  val onePayment = f.payments <= 1
  val endStays = ended implies f.state == "receipt"
  val moneyFollows = f.amount == due(f)
  val answersWhatWasSeen = not(blind)
}
