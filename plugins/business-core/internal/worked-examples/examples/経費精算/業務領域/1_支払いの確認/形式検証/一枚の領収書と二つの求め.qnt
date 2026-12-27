// 一枚の領収書が二つの求めの支払いを合わせていても、合計が領収書と同じになるか。
module shared_receipt {
  // どの決まりを当てるか。すべて真の ALL が、業務知識の決まりである。
  //   manyRequests  一枚の領収書で、二つ以上の求めを終えられる
  //   splits        結び付く支払いが二つなら、領収書を分けて結び付ける
  //   sumsUp        分け方の合計が領収書と同じ時だけ受ける
  //   fresh         求めた人が見た支払いと、確定する時点の支払いが違えば、受けない
  //   asksMakino    ほかの買い物の分は、槙野が割り当てるまで、どの支払いにも足さない
  //   joinsCounted  割り当てる先がもう数えている支払いなら、足さずに、領収書を結び付けるだけにする
  type Rule = { manyRequests: bool, splits: bool, sumsUp: bool, fresh: bool, asksMakino: bool, joinsCounted: bool }
  pure val ALL: Rule = { manyRequests: true, splits: true, sumsUp: true, fresh: true, asksMakino: true, joinsCounted: true }

  // 求め 1 と 2。書店で別々に買った。領収書は 3 とする。ほかの買い物が 1 入っていることもある。
  pure val REQUESTS: Set[int] = Set(1, 2)
  pure val RECEIPT = 3
  // state    求めの状態。waiting、accepted、declined、receipt（領収書がそろった）、withdrawn（取り下げた）
  // approved 槙野が最後に認めた額。0 は、一度も認めていない
  // home     求めの支払い。0 は無い。1 と 2 はそれぞれの支払い、3 は二つがまとまった支払い
  // share    領収書のうち、求めた人が書いた、その支払いの分の金額。0 は、結び付いていない。4 は、領収書だけの支払い
  // extra    領収書のうち、求めた人が、ほかの買い物の分だと書いた金額
  // put      槙野が extra を割り当てた支払い。0 は、まだ割り当てていない。5 は、相良ではない人が払った支払い
  // card     5 の支払いを、カードの明細で、もう 1 と数えている
  // decided  槙野が、extra の行き先を決めた（検査のためだけに持つ）
  type Facts = { state: int -> str, approved: int -> int, home: int -> int, share: int -> int, extra: int, put: int, card: bool, decided: bool }
  type Draft = { step: str, chosen: Set[int], seen: Set[int], first: int, extra: int }

  var f: Facts
  var draft: Draft              // 求めた人が書いている、領収書の出し方
  // 求めた人が、その領収書に入っていると申し出た求め。書いている間に支払いが変わって断られたら、見直して申し出るので、入れない。
  var said: Set[int]

  pure def open(x: Facts, i: int): bool = Set("waiting", "accepted", "declined").contains(x.state.get(i))
  pure def homes(x: Facts, s: Set[int]): Set[int] = s.map(i => x.home.get(i)).filter(p => p > 0)
  pure def placed(x: Facts, p: int): int = x.share.get(p) + (if (x.put == p) x.extra else 0)
  pure def linked(x: Facts): Set[int] = Set(1, 2, 3, 4).filter(p => placed(x, p) > 0)
  // 支払いの金額。店の領収書があれば、その分の額。無ければ、いま認めている額。
  pure def amount(x: Facts, p: int): int = {
    val held = REQUESTS.filter(i => x.home.get(i) == p and x.state.get(i) == "accepted")
    if (placed(x, p) > 0) placed(x, p)
    else held.fold(0, (a, i) => if (x.approved.get(i) > a) x.approved.get(i) else a)
  }
  // 相良に返す支払いの合計。5 は入れない。
  pure def total(x: Facts): int = Set(1, 2, 3, 4).filter(p => p == 4 or REQUESTS.exists(i => x.home.get(i) == p)).fold(0, (a, p) => a + amount(x, p))

  // 相良ではない人が払った支払いの金額。
  pure def byOther(r: Rule, x: Facts): int = {
    val got = if (x.put == 5) x.extra else 0
    if (not(x.card)) got else if (r.joinsCounted) 1 else 1 + got
  }
  pure val NOSHARE: int -> int = Set(1, 2, 3, 4).mapBy(p => 0)
  action init = { nondet card = Set(true, false).oneOf() initWith(card) }
  action initWith(card: bool): bool = all {
    f' = { state: REQUESTS.mapBy(i => "waiting"), approved: REQUESTS.mapBy(i => 0), home: REQUESTS.mapBy(i => 0), share: NOSHARE,
      extra: 0, put: 0, card: card, decided: false },
    draft' = { step: "まだ", chosen: Set(), seen: Set(), first: 0, extra: 0 }, said' = Set(),
  }
  // 槙野が、額を確かめて認める。前にも認めていれば、同じ支払いに戻る。
  // 領収書がもう記録されていて、日付が近ければ、出金伝票の行き先を槙野が答え、領収書の支払いに入れる。
  // 日付が離れていれば（near が偽）、候補に見つからず、別の支払いになる。
  action accept(i: int, a: int, near: bool): bool = all {
    Set("waiting", "declined").contains(f.state.get(i)),
    f' = { ...f, state: f.state.set(i, "accepted"), approved: f.approved.set(i, a),
      home: f.home.set(i, if (f.home.get(i) > 0) f.home.get(i) else if (near and f.put == 4) 4 else if (near and linked(f).size() == 1) linked(f).fold(0, (q, p) => p) else i) },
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
  // 求めた人が、領収書に入っている求めを選び、分け方と、ほかの買い物の分 extra を書く。first は、番号の小さい支払いの分。
  // 槙野が割り当てた後に分け直せば、割り当ても決め直してもらう。
  action write(s: Set[int], first: int, extra: int): bool = all {
    draft.step != "書いた", s != Set(), s.forall(i => open(f, i)),
    homes(f, s.union(ended(f))).size() > 1 implies first + extra < RECEIPT,
    draft' = { step: "書いた", chosen: s, seen: homes(f, s.union(ended(f))), first: first, extra: extra }, f' = f, said' = said,
  }
  // 領収書を出す。
  action submit(r: Rule): bool = {
    val s = draft.chosen
    val all2 = s.union(ended(f))
    val ps = homes(f, all2)
    val two = ps.size() > 1
    val stale = r.fresh and ps != draft.seen
    val now = if (r.fresh) ps else draft.seen
    val extra = draft.extra
    val rest = if (r.sumsUp) RECEIPT - extra - draft.first else 2
    val small = now.fold(9, (a, p) => if (p < a) p else a)
    val big = now.fold(0, (a, p) => if (p > a) p else a)
    val shares: int -> int =
      if (now == Set()) NOSHARE.set(4, RECEIPT - extra)
      else if (now.size() == 1) now.fold(NOSHARE, (m, p) => m.set(p, RECEIPT - extra))
      else if (r.splits) NOSHARE.set(small, draft.first).set(big, rest)
      else NOSHARE.set(small, RECEIPT).set(big, RECEIPT)
    val ok = and {
      s.forall(i => open(f, i)),
      not(stale),
      r.manyRequests or (s.size() == 1 and ended(f) == Set()),
      (two and r.splits) implies rest > 0,
    }
    all {
      draft.step == "書いた", draft' = { ...draft, step: "済み" }, said' = if (stale) said else said.union(s),
      f' = if (ok) { ...f, state: REQUESTS.mapBy(i => if (s.contains(i)) "receipt" else f.state.get(i)), share: shares, extra: extra, decided: false,
        put: if (r.asksMakino or extra == 0) 0 else if (now == Set()) 4 else small } else f,
    }
  }
  // 槙野が、ほかの買い物の品目と、だれが払ったかを確かめ、支払いに割り当てる。後から割り当て直すこともできる。
  // どの支払いを選んでも、性質が保たれるかを調べる。終わっていない求めの支払いだと分かれば、求めた人が、求めを足して分け直す。
  action allot(p: int): bool = all {
    linked(f) != Set(), f.extra > 0, p != f.put,
    if (Set(4, 5).contains(p)) true else f.share.get(p) > 0,
    f' = { ...f, put: p, decided: true }, draft' = draft, said' = said,
  }
  action stutter = all { f' = f, draft' = draft, said' = said }
  action stepBy(r: Rule): bool = any {
    { nondet i = REQUESTS.oneOf() nondet a = Set(1, 2).oneOf() nondet near = Set(true, false).oneOf() accept(i, a, near) },
    { nondet i = REQUESTS.oneOf() decline(i) }, { nondet i = REQUESTS.oneOf() withdraw(i) }, merge,
    { nondet s = Set(Set(1), Set(2), Set(1, 2)).oneOf() nondet first = Set(1, 2).oneOf() nondet extra = Set(0, 1).oneOf() write(s, first, extra) },
    { nondet p = 1.to(5).oneOf() allot(p) },
    submit(r), stutter,
  }
  action step = stepBy(ALL)

  val recorded = linked(f) != Set()
  // 領収書を受け、いま認めている求めも、すべてその領収書に入ると申し出ていれば、
  // 相良に返す支払いと、割り当てを待つ分と、ほかの人が払った分を足すと、領収書と同じである。
  val totalIsReceipt = (recorded and draft.step == "済み" and REQUESTS.forall(i => f.state.get(i) != "accepted" or said.contains(i))) implies
    total(f) + (if (f.put == 0) f.extra else 0) + (if (f.put == 5) f.extra else 0) == RECEIPT
  // 求めた人が書いた分と、ほかの買い物の分を足すと、領収書の金額になる。
  val sharesSumUp = recorded implies Set(1, 2, 3, 4).fold(0, (a, p) => a + f.share.get(p)) + f.extra == RECEIPT
  // ほかの買い物の分は、槙野が決めるまで、どの支払いの金額にも入らない。
  val extraWaits = (f.extra > 0 and f.put > 0) implies f.decided
  // ほかの人が払った支払いは、領収書と明細の両方があっても、一度だけ数える。
  val otherOnce = byOther(ALL, f) <= 1
  // 領収書を分けた先は、どれも、いまある支払いである。
  val sharesFollow = linked(f).forall(p => p == 4 or REQUESTS.exists(i => f.home.get(i) == p))
  // 認めた二つを別の支払いと数えている間に領収書を受けても、支払いは一件に減らない。
  val bothRemain = (REQUESTS.forall(i => f.state.get(i) == "receipt") and f.home.get(1) == 1 and f.home.get(2) == 2) implies (placed(f, 1) > 0 and placed(f, 2) > 0)
  // 一枚の領収書を、一つの求めの分だと申し出たままなら、合計は多いままになりうる（残る危険）。
  val evenIfForgotten = recorded implies total(f) <= RECEIPT

  // 相良が、本の領収書に、槙野がカードで払った文具も入っていると伝える。槙野が決めるまで足さず、決めた後も相良に返さない。
  run otherPaidTest = initWith(true).then(accept(1, 2, false)).then(write(Set(1), 1, 1)).then(submit(ALL)).expect(total(f) == 2 and f.put == 0)
    .then(allot(5)).expect(total(f) == 2 and byOther(ALL, f) == 1)
  // ほかの買い物が、相良の別の求めの支払いだった。求めを足して、分け直す。
  run otherRequestTest = initWith(false).then(accept(1, 2, false)).then(accept(2, 1, false)).then(write(Set(1), 1, 1)).then(submit(ALL))
    .then(allot(4)).then(write(Set(2), 2, 0)).then(submit(ALL)).expect(total(f) == 3 and f.put == 0 and f.state.get(2) == "receipt")
  // 認めた二つの求めの領収書を、分けて出す。
  run bothTest = initWith(false).then(accept(1, 2, false)).then(accept(2, 1, false)).then(write(Set(1, 2), 2, 0)).then(submit(ALL))
    .expect(total(f) == 3 and amount(f, 1) == 2 and amount(f, 2) == 1 and REQUESTS.forall(i => f.state.get(i) == "receipt"))
  // 認めた額と領収書が違っても、領収書に合わせて分ける。
  run otherAmountTest = initWith(false).then(accept(1, 2, false)).then(accept(2, 2, false)).then(write(Set(1, 2), 2, 0)).then(submit(ALL)).expect(total(f) == 3)
  // まだ認めていない二つの求めの領収書は、一件の支払いになる。
  run notAcceptedTest = initWith(false).then(write(Set(1, 2), 1, 0)).then(submit(ALL)).expect(total(f) == 3 and linked(f) == Set(4))
  // 片方だけの領収書として出し、後で気づいて足す。
  run addLaterTest = initWith(false).then(accept(1, 2, false)).then(accept(2, 1, false)).then(write(Set(1), 1, 0)).then(submit(ALL)).expect(total(f) == 4)
    .then(write(Set(2), 2, 0)).then(submit(ALL)).expect(total(f) == 3 and amount(f, 1) == 2)
  // 書いている間に、槙野が二つを一件にまとめる。受けず、見直して出せる。
  run mergedWhileWritingTest = initWith(false).then(accept(1, 2, false)).then(accept(2, 2, false)).then(write(Set(1, 2), 1, 0)).then(merge).then(submit(ALL)).expect(not(recorded))
    .then(write(Set(1, 2), 1, 0)).then(submit(ALL)).expect(total(f) == 3 and linked(f) == Set(3))
}
