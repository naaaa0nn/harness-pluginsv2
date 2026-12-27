// 一枚の領収書が二つの求めの支払いを合わせていても、合計が領収書と同じになるか。
module shared_receipt {
  // どの決まりを当てるか。すべて真の ALL が、業務知識の決まりである。
  //   manyRequests  一枚の領収書で、二つ以上の求めを終えられる
  //   splits        結び付く支払いが二つなら、領収書を分けて結び付ける
  //   sumsUp        分け方の合計が領収書と同じ時だけ受ける
  //   fresh         求めた人が見た支払いと、確定する時点の支払いが違えば、受けない
  type Rule = { manyRequests: bool, splits: bool, sumsUp: bool, fresh: bool }
  pure val ALL: Rule = { manyRequests: true, splits: true, sumsUp: true, fresh: true }

  // 求め 1 と 2。書店で別々に買った。領収書は、二つを合わせて 3 とする。
  pure val REQUESTS: Set[int] = Set(1, 2)
  pure val RECEIPT = 3
  // state    求めの状態。waiting、accepted、declined、receipt（領収書がそろった）、withdrawn（取り下げた）
  // approved 槙野が最後に認めた額。0 は、一度も認めていない
  // home     求めの支払い。0 は無い。1 と 2 はそれぞれの支払い、3 は二つがまとまった支払い
  // share    領収書のうち、その支払いの分の金額。0 は、結び付いていない。4 は、領収書だけの支払い
  type Facts = { state: int -> str, approved: int -> int, home: int -> int, share: int -> int }
  type Draft = { step: str, chosen: Set[int], seen: Set[int], first: int }

  var f: Facts
  var draft: Draft              // 求めた人が書いている、領収書の出し方
  // 求めた人が、その領収書に入っていると申し出た求め。書いている間に支払いが変わって断られたら、見直して申し出るので、入れない。
  var said: Set[int]

  pure def open(x: Facts, i: int): bool = Set("waiting", "accepted", "declined").contains(x.state.get(i))
  pure def homes(x: Facts, s: Set[int]): Set[int] = s.map(i => x.home.get(i)).filter(p => p > 0)
  pure def linked(x: Facts): Set[int] = Set(1, 2, 3, 4).filter(p => x.share.get(p) > 0)
  // 支払いの金額。店の領収書があれば、その分の額。無ければ、いま認めている額。
  pure def amount(x: Facts, p: int): int = {
    val held = REQUESTS.filter(i => x.home.get(i) == p and x.state.get(i) == "accepted")
    if (x.share.get(p) > 0) x.share.get(p)
    else held.fold(0, (a, i) => if (x.approved.get(i) > a) x.approved.get(i) else a)
  }
  pure def total(x: Facts): int = Set(1, 2, 3, 4).filter(p => p == 4 or REQUESTS.exists(i => x.home.get(i) == p)).fold(0, (a, p) => a + amount(x, p))

  pure val NOSHARE: int -> int = Set(1, 2, 3, 4).mapBy(p => 0)
  action init = all {
    f' = { state: REQUESTS.mapBy(i => "waiting"), approved: REQUESTS.mapBy(i => 0), home: REQUESTS.mapBy(i => 0), share: NOSHARE },
    draft' = { step: "まだ", chosen: Set(), seen: Set(), first: 0 }, said' = Set(),
  }
  // 槙野が、額を確かめて認める。前にも認めていれば、同じ支払いに戻る。
  // 領収書がもう記録されていて、日付が近ければ、出金伝票の行き先を槙野が答え、領収書の支払いに入れる。
  // 日付が離れていれば（near が偽）、候補に見つからず、別の支払いになる。
  action accept(i: int, a: int, near: bool): bool = all {
    Set("waiting", "declined").contains(f.state.get(i)),
    f' = { ...f, state: f.state.set(i, "accepted"), approved: f.approved.set(i, a),
      home: f.home.set(i, if (f.home.get(i) > 0) f.home.get(i) else if (near and linked(f).size() == 1) linked(f).fold(0, (q, p) => p) else i) },
    draft' = draft, said' = said,
  }
  action decline(i: int): bool = all {
    Set("waiting", "accepted").contains(f.state.get(i)), f' = { ...f, state: f.state.set(i, "declined") }, draft' = draft, said' = said,
  }
  action withdraw(i: int): bool = all {
    Set("waiting", "declined").contains(f.state.get(i)), f' = { ...f, state: f.state.set(i, "withdrawn") }, draft' = draft, said' = said,
  }
  // 槙野が、二つの出金伝票は同じ買い物だと答える。
  action merge: bool = all {
    homes(f, REQUESTS) == Set(1, 2), linked(f) == Set(), REQUESTS.forall(i => f.state.get(i) == "accepted"),
    f' = { ...f, home: REQUESTS.mapBy(i => 3) }, draft' = draft, said' = said,
  }
  // 前にこの領収書で終えた求め
  pure def ended(x: Facts): Set[int] = REQUESTS.filter(i => x.state.get(i) == "receipt")
  // 求めた人が、領収書に入っている求めを選び、分け方を書く。first は、番号の小さい支払いの分。
  action write(s: Set[int], first: int): bool = all {
    draft.step != "書いた", s != Set(), s.forall(i => open(f, i)),
    draft' = { step: "書いた", chosen: s, seen: homes(f, s.union(ended(f))), first: first }, f' = f, said' = said,
  }
  // 領収書を出す。
  action submit(r: Rule): bool = {
    val s = draft.chosen
    val all2 = s.union(ended(f))
    val ps = homes(f, all2)
    val two = ps.size() > 1
    val stale = r.fresh and ps != draft.seen
    val now = if (r.fresh) ps else draft.seen
    val rest = if (r.sumsUp) RECEIPT - draft.first else 2
    val shares: int -> int =
      if (now == Set()) NOSHARE.set(4, RECEIPT)
      else if (now.size() == 1) now.fold(NOSHARE, (m, p) => m.set(p, RECEIPT))
      else if (r.splits) NOSHARE.set(1, draft.first).set(2, rest)
      else NOSHARE.set(1, RECEIPT).set(2, RECEIPT)
    val ok = and {
      s.forall(i => open(f, i)),
      not(stale),
      r.manyRequests or (s.size() == 1 and ended(f) == Set()),
      (two and r.splits) implies (Set(1, 2) == ps and rest > 0),
    }
    all {
      draft.step == "書いた", draft' = { ...draft, step: "済み" }, said' = if (stale) said else said.union(s),
      f' = if (ok) { ...f, state: REQUESTS.mapBy(i => if (s.contains(i)) "receipt" else f.state.get(i)), share: shares } else f,
    }
  }
  action stutter = all { f' = f, draft' = draft, said' = said }
  action stepBy(r: Rule): bool = any {
    { nondet i = REQUESTS.oneOf() nondet a = Set(1, 2).oneOf() nondet near = Set(true, false).oneOf() accept(i, a, near) },
    { nondet i = REQUESTS.oneOf() decline(i) }, { nondet i = REQUESTS.oneOf() withdraw(i) }, merge,
    { nondet s = Set(Set(1), Set(2), Set(1, 2)).oneOf() nondet first = Set(1, 2).oneOf() write(s, first) },
    submit(r), stutter,
  }
  action step = stepBy(ALL)

  val recorded = linked(f) != Set()
  // 領収書を受け、いま認めている求めも、すべてその領収書に入ると申し出ていれば、合計は領収書と同じである。
  val totalIsReceipt = (recorded and draft.step == "済み" and REQUESTS.forall(i => f.state.get(i) != "accepted" or said.contains(i))) implies total(f) == RECEIPT
  // 領収書を結び付けた支払いの金額を足すと、領収書の金額になる。
  val sharesSumUp = recorded implies linked(f).fold(0, (a, p) => a + f.share.get(p)) == RECEIPT
  // 領収書を分けた先は、どれも、いまある支払いである。
  val sharesFollow = linked(f).forall(p => p == 4 or REQUESTS.exists(i => f.home.get(i) == p))
  // 認めた二つを別の支払いと数えている間に領収書を受けても、支払いは一件に減らない。
  val bothRemain = (REQUESTS.forall(i => f.state.get(i) == "receipt") and f.home.get(1) == 1 and f.home.get(2) == 2) implies (f.share.get(1) > 0 and f.share.get(2) > 0)
  // 一枚の領収書を、一つの求めの分だと申し出たままなら、合計は多いままになりうる（残る危険）。
  val evenIfForgotten = recorded implies total(f) <= RECEIPT

  // 認めた二つの求めの領収書を、分けて出す。
  run bothTest = init.then(accept(1, 2, false)).then(accept(2, 1, false)).then(write(Set(1, 2), 2)).then(submit(ALL))
    .expect(total(f) == 3 and amount(f, 1) == 2 and amount(f, 2) == 1 and REQUESTS.forall(i => f.state.get(i) == "receipt"))
  // 認めた額と領収書が違っても、領収書に合わせて分ける。
  run otherAmountTest = init.then(accept(1, 2, false)).then(accept(2, 2, false)).then(write(Set(1, 2), 2)).then(submit(ALL)).expect(total(f) == 3)
  // まだ認めていない二つの求めの領収書は、一件の支払いになる。
  run notAcceptedTest = init.then(write(Set(1, 2), 1)).then(submit(ALL)).expect(total(f) == 3 and linked(f) == Set(4))
  // 片方だけの領収書として出し、後で気づいて足す。
  run addLaterTest = init.then(accept(1, 2, false)).then(accept(2, 1, false)).then(write(Set(1), 1)).then(submit(ALL)).expect(total(f) == 4)
    .then(write(Set(2), 2)).then(submit(ALL)).expect(total(f) == 3 and amount(f, 1) == 2)
  // 書いている間に、槙野が二つを一件にまとめる。受けず、見直して出せる。
  run mergedWhileWritingTest = init.then(accept(1, 2, false)).then(accept(2, 2, false)).then(write(Set(1, 2), 1)).then(merge).then(submit(ALL)).expect(not(recorded))
    .then(write(Set(1, 2), 1)).then(submit(ALL)).expect(total(f) == 3 and linked(f) == Set(3))
}
