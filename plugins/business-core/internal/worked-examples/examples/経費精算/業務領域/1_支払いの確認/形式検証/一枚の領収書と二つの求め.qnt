// 一枚の領収書に、二つの求めの支払いや、ほかの買い物が入っていても、二度数えないか。
// 確かめる決まり：業務知識「求めた支払いの領収書を出す」、「状態不変条件6」
//
// 求めごとに、領収書のうち、その支払いの分の額（part）を書く。書いた分だけを数え、残りはどこにも足さない。
// 読む一歩と、確定する一歩に分けた。確定した後、応答が届かずに、同じ入力がもう一度届くこともある。
//
//   quint verify "一枚の領収書と二つの求め.qnt" --backend=tlc --invariants partsWithin onlyWhatWasBought partHasPayment overwritesOnlyWhatWasSeen declinedIsZero
//   quint verify "一枚の領収書と二つの求め.qnt" --backend=tlc --invariants evenIfForgotten → 違反。残る危険を示す
//   quint test "一枚の領収書と二つの求め.qnt"
module shared_receipt {
  // どの決まりを当てるか。すべて真の ALL が、業務知識の決まりである。
  //   asksPart    領収書のうち、その支払いの分の額を書く。偽なら、領収書の全額をその支払いの金額とする
  //   sumFresh    書いた分の合計が領収書を超えないかを、確定する時点の額で確かめる
  //   partFresh   書き直す時に、見た額が、確定する時点の額と違えば受けない
  //   reusesPayment 認めた支払いがあれば、同じ支払いに結び付ける
  type Rule = { asksPart: bool, sumFresh: bool, partFresh: bool, reusesPayment: bool }
  pure val ALL: Rule = { asksPart: true, sumFresh: true, partFresh: true, reusesPayment: true }

  // 求め 1 と 2。書店で別々に買い、本当は 2 と 1 である。領収書は 4 で、ほかの人の買い物が 1 入っている。
  pure val REQUESTS: Set[int] = Set(1, 2)
  pure val RECEIPT = 4
  pure val BOUGHT: int -> int = Map(1 -> 2, 2 -> 1)
  // state    求めの状態。none（まだ求めていない）、waiting、accepted、declined、receipt（領収書がそろった）
  // approved 槙野が最後に認めた額
  // home     求めの支払い。0 は無い。3 は、槙野が一件にまとめた支払い
  // part     領収書のうち、この求めの支払いの分として書いた額。0 は、まだ書いていない
  // whole    求めを選ばずに記録した領収書の支払い。0 は、記録していないか、求めの領収書として出した。4 は、領収書だけの支払い
  // extraPay 前の支払いに結び付けずに作った、余分な支払いの金額
  type Facts = { state: int -> str, approved: int -> int, home: int -> int, part: int -> int, whole: int, extraPay: int }
  type Draft = { on: bool, of: int, part: int, seenPart: int, seenOther: int }
  pure val SCREENS: Set[str] = Set("PC", "電話")
  pure val EMPTY: Draft = { on: false, of: 1, part: 0, seenPart: 0, seenOther: 0 }

  var f: Facts
  var drafts: str -> Draft
  var said: int -> int // 求めた人が、その支払いの分だと最後に書いて受けられた額（検査のためだけに持つ）
  var blind: bool      // 見ていない額を書き換えた（検査のためだけに持つ）

  pure def sumParts(x: Facts, s: Set[int]): int = s.fold(0, (a, i) => a + x.part.get(i))
  pure def other(i: int): int = 3 - i
  // 支払いの金額。求めの領収書があれば、書いた分の合計。無ければ、いま認めている額。
  pure def amount(x: Facts, p: int): int = {
    val held = REQUESTS.filter(i => x.home.get(i) == p)
    val parts = sumParts(x, held)
    if (x.whole == p) RECEIPT
    else if (parts > 0) parts
    else held.fold(0, (a, i) => if (x.state.get(i) == "accepted" and x.approved.get(i) > a) x.approved.get(i) else a)
  }
  pure def total(x: Facts): int = Set(1, 2, 3, 4).fold(0, (a, p) => a + amount(x, p)) + x.extraPay

  action init = all {
    f' = { state: REQUESTS.mapBy(i => "none"), approved: REQUESTS.mapBy(i => 0), home: REQUESTS.mapBy(i => 0), part: REQUESTS.mapBy(i => 0), whole: 0, extraPay: 0 },
    drafts' = SCREENS.mapBy(s => EMPTY), blind' = false, said' = REQUESTS.mapBy(i => 0),
  }
  // 払った人が求める。一つ目の領収書を出した後に、残りの買い物に気づいて求めることもある。
  action ask(i: int): bool = all { f.state.get(i) == "none", f' = { ...f, state: f.state.set(i, "waiting") }, drafts' = drafts, blind' = blind, said' = said }
  action accept(i: int, a: int): bool = all {
    Set("waiting", "declined").contains(f.state.get(i)),
    f' = { ...f, state: f.state.set(i, "accepted"), approved: f.approved.set(i, a), home: f.home.set(i, if (f.home.get(i) > 0) f.home.get(i) else i) },
    drafts' = drafts, blind' = blind, said' = said,
  }
  action decline(i: int): bool = all {
    Set("waiting", "accepted").contains(f.state.get(i)), f' = { ...f, state: f.state.set(i, "declined") }, drafts' = drafts, blind' = blind, said' = said,
  }
  // 槙野が、認めた二つは同じ買い物だと答える。
  action merge: bool = all {
    REQUESTS.forall(i => f.home.get(i) == i), f' = { ...f, home: REQUESTS.mapBy(i => 3), whole: if (Set(1, 2).contains(f.whole)) 3 else f.whole }, drafts' = drafts, blind' = blind, said' = said,
  }
  // 求めた人が、求めを一つ選び、領収書のうち、その支払いの分を書く。前に書いた分も書き直せる。
  action write(s: str, i: int, n: int): bool = all {
    f.state.get(i) != "none", not(drafts.get(s).on), drafts' = drafts.set(s, { on: true, of: i, part: n, seenPart: f.part.get(i), seenOther: f.part.get(other(i)) }), f' = f, blind' = blind, said' = said,
  }
  // 出す。again が真なら、応答が届かず、同じ入力がもう一度届く。
  action submit(r: Rule, s: str, again: bool): bool = {
    val d = drafts.get(s)
    val i = d.of
    val n = if (r.asksPart) d.part else RECEIPT
    val rest = if (r.sumFresh) f.part.get(other(i)) else d.seenOther
    val stale = f.part.get(i) != d.seenPart
    val ok = and { f.whole == 0, r.partFresh implies not(stale), r.asksPart implies n + rest <= RECEIPT }
    val had = f.home.get(i) > 0
    all {
      d.on, drafts' = if (again) drafts else drafts.set(s, EMPTY),
      f' = if (not(ok)) f
        else if (r.reusesPayment or not(had)) { ...f, state: f.state.set(i, "receipt"), part: f.part.set(i, n), home: f.home.set(i, if (had) f.home.get(i) else i) }
        else { ...f, state: f.state.set(i, "receipt"), extraPay: n },
      blind' = (blind or (ok and stale and n != f.part.get(i))), said' = if (ok) said.set(i, d.part) else said,
    }
  }
  // 求めを選ばずに、領収書を記録した。
  action record: bool = all { f.whole == 0, sumParts(f, REQUESTS) == 0, f.extraPay == 0, f' = { ...f, whole: 4 }, drafts' = drafts, blind' = blind, said' = said }
  // 槙野が、その領収書は、認めた支払いと同じ支払いだと答える。
  action join(p: int): bool = all {
    f.whole > 0, f.whole != p, REQUESTS.exists(i => f.home.get(i) == p), f' = { ...f, whole: p }, drafts' = drafts, blind' = blind, said' = said,
  }
  action stutter = all { f' = f, drafts' = drafts, blind' = blind, said' = said }
  action stepBy(r: Rule): bool = any {
    { nondet i = REQUESTS.oneOf() ask(i) },
    { nondet i = REQUESTS.oneOf() nondet a = Set(1, 2).oneOf() accept(i, a) },
    { nondet i = REQUESTS.oneOf() decline(i) }, merge, record,
    { nondet p = Set(1, 2, 3).oneOf() join(p) },
    { nondet s = SCREENS.oneOf() nondet i = REQUESTS.oneOf() nondet n = 1.to(4).oneOf() write(s, i, n) },
    { nondet s = SCREENS.oneOf() nondet again = Set(true, false).oneOf() submit(r, s, again) }, stutter,
  }
  action step = stepBy(ALL)

  // 書いた分の合計は、領収書の金額を超えない。
  val partsWithin = sumParts(f, REQUESTS) <= RECEIPT
  // 求めごとの領収書で、認めた額も書いた分も本当の額なら、支払いの合計は、いま数える買い物の合計である。ほかの人の買い物は入らない。
  val honest = REQUESTS.forall(i => and {
    f.state.get(i) == "accepted" implies f.approved.get(i) == BOUGHT.get(i),
    f.state.get(i) == "receipt" implies said.get(i) == BOUGHT.get(i),
  })
  val onlyWhatWasBought = (honest and f.whole == 0 and not(REQUESTS.exists(i => f.home.get(i) == 3))) implies
    total(f) == REQUESTS.filter(i => Set("accepted", "receipt").contains(f.state.get(i))).fold(0, (a, i) => a + BOUGHT.get(i))
  // 書いた分のある求めには、数える支払いがある。
  val partHasPayment = REQUESTS.forall(i => f.part.get(i) > 0 implies (f.home.get(i) > 0 and f.state.get(i) == "receipt"))
  // 書き直しは、求めた人が見た額の上にだけ当たる。
  val overwritesOnlyWhatWasSeen = not(blind)
  // 求めを選ばずに記録した領収書を、認めた支払いに結び付け、もう一方を認めないと決めれば、領収書の金額だけになる。
  val declinedIsZero = (Set(1, 2).contains(f.whole) and f.state.get(other(if (f.whole == 1) 1 else 2)) == "declined") implies total(f) == RECEIPT
  // ほかの買い物も入っていると気づかずに書けば、合計は多いままになりうる（残る危険）。
  val evenIfForgotten = total(f) <= RECEIPT

  // 認めた二つの求めに、同じ領収書を、順に出す。支払いは二件のままで、残りの 1 は数えない。
  run bothTest = init.then(ask(1)).then(ask(2)).then(accept(1, 2)).then(accept(2, 1)).then(write("PC", 1, 2)).then(submit(ALL, "PC", false)).expect(total(f) == 3)
    .then(write("PC", 2, 1)).then(submit(ALL, "PC", false)).expect(total(f) == 3 and amount(f, 1) == 2 and amount(f, 2) == 1)
  // 一つ目だけに領収書を出し、二つ目は認めたままにする。合計は同じである。
  run oneOnlyTest = init.then(ask(1)).then(ask(2)).then(accept(1, 1)).then(accept(2, 1)).then(write("PC", 1, 2)).then(submit(ALL, "PC", false)).expect(total(f) == 3 and f.state.get(2) == "accepted")
  // 領収書の全額を一つ目の分だと書いた後で気づき、書き直す。
  run rewriteTest = init.then(ask(1)).then(ask(2)).then(accept(1, 2)).then(accept(2, 1)).then(write("PC", 1, 4)).then(submit(ALL, "PC", false)).expect(total(f) == 5)
    .then(write("PC", 1, 2)).then(submit(ALL, "PC", false)).expect(total(f) == 3)
  // 二つの画面から、別々の求めの分を書く。合わせて領収書を超える後の方は、受けない。
  run twoScreensTest = init.then(ask(1)).then(ask(2)).then(write("PC", 1, 3)).then(write("電話", 2, 2)).then(submit(ALL, "PC", false)).then(submit(ALL, "電話", false)).expect(f.part.get(1) == 3 and f.part.get(2) == 0)
  // 書き直した後に、前の入力がもう一度届く。
  run lateAgainTest = init.then(ask(1)).then(ask(2)).then(write("PC", 1, 4)).then(submit(ALL, "PC", true)).then(write("電話", 1, 2)).then(submit(ALL, "電話", false)).then(submit(ALL, "PC", false)).expect(f.part.get(1) == 2)
  // 書いている間に、槙野が二つを一件にまとめる。分は求めに付くので、まとまった支払いの金額になる。
  run mergedWhileWritingTest = init.then(ask(1)).then(ask(2)).then(accept(1, 2)).then(accept(2, 2)).then(write("PC", 1, 2)).then(merge).then(submit(ALL, "PC", false)).expect(total(f) == 2 and amount(f, 3) == 2)
  // 求めを選ばずに領収書を記録した。槙野が一つ目と同じ支払いだと答え、二つ目を認めないと決める。
  run recordedAloneTest = init.then(ask(1)).then(ask(2)).then(accept(1, 2)).then(accept(2, 1)).then(record).expect(total(f) == 7).then(join(1)).then(decline(2)).expect(total(f) == 4)
  // 一つ目の分を書いた後で、残りの買い物に気づく。求めて、認められる前に、同じ領収書の分を書く。
  run askedLaterTest = init.then(ask(1)).then(accept(1, 2)).then(write("PC", 1, 2)).then(submit(ALL, "PC", false)).then(ask(2)).expect(total(f) == 2)
    .then(write("PC", 2, 1)).then(submit(ALL, "PC", false)).expect(total(f) == 3 and amount(f, 2) == 1 and f.state.get(2) == "receipt")
}
