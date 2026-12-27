// 二つの求めに一枚の領収書を出す時、別の画面で同時に分を書いても、合計が領収書を超えないか。
// 性質と、もとになる決まり：
//   withinReceipt   [領収書を出せない支払いの求め](../題材の説明.md#立替)。同じ領収書に書いた分の合計は、領収書の額を超えない
//   amountFollows   [領収書を出せない支払いの求め](../題材の説明.md#立替)。分を書いた支払いの金額は、書いた分である。書いていなければ、認めた額である
//   partAsSeen      [見た内容の確認](../題材の説明.md#知らせと支払い)、[領収書を出せない支払いの求め](../題材の説明.md#立替)。見た後に書き直された分には、重ねて書かない
//
// 本の求め1と、図録の求め2がある。領収書は3で、書く分は1から3。認める額は1か2。一つの求めの分は、二度まで書ける。
// 書く人は、二つの画面を同時に使う。どの画面も、見て書く一歩と、確定する一歩に分けた。確定する前に、何度でも止まりうる。
// 捨てたもの：振込と返しすぎ、槙野の答えを見た内容の番号と比べること（[求めと手配の重なり](../形式検証/検証の記録.md#領収書を出せない支払いの求めと振込の手配が別の画面で重なる)で調べる）、槙野が支払いをまとめること（業務の側の検証で調べる）。
//
//   quint verify "一枚の領収書と二つの求めの確定.qnt" --backend=tlc --invariants withinReceipt amountFollows partAsSeen → 違反なし
//   quint test "一枚の領収書と二つの求めの確定.qnt" → 重なりが起きる例
module receipt_for_two {
  // どの仕組みを当てるか。
  //   rereads    ロックの後に、同じ領収書に書いた分の合計を読み直す。偽なら、書き始めた時に読んだ合計を使う
  //   compares   書き始めた時に見た分と、いまの分を比べる
  //   together   分と支払いの金額を、一つのトランザクションで確定する
  type Design = { rereads: bool, compares: bool, together: bool }
  pure val ALL: Design = { rereads: true, compares: true, together: true }
  pure val REQUESTS: Set[int] = Set(1, 2)
  pure val WRITERS: Set[int] = Set(1, 2)
  pure val RECEIPT = 3
  // turn は、分を書いた回数。part は書いた分で、0 はまだ書いていない。yen は支払いの金額で、0 は支払いが無い
  type Req = { state: str, granted: int, part: int, turn: int, yen: int }
  // 書いている途中の一件。seen は見た回数、others は書き始めた時に読んだ、ほかの求めの分の合計
  type Draft = { on: bool, req: int, part: int, seen: int, others: int }
  pure val NO_DRAFT: Draft = { on: false, req: 1, part: 0, seen: 0, others: 0 }
  var reqs: int -> Req
  var drafts: int -> Draft
  var half: Set[int]           // 分だけを確定し、支払いの金額をまだ直していない求め
  var unseen: bool             // 見た後に書き直された分に、重ねて書いた（検査のためだけに持つ）

  action init = all {
    reqs' = REQUESTS.mapBy(_ => { state: "waiting", granted: 0, part: 0, turn: 0, yen: 0 }), drafts' = WRITERS.mapBy(_ => NO_DRAFT), half' = Set(), unseen' = false,
  }
  // 槙野が、認める額を決める。a が 0 なら、認めないと決める。領収書がそろった求めは、もう変えられない。
  action answer(i: int, a: int): bool = all {
    reqs.get(i).state != "receipt", reqs' = reqs.set(i, { ...reqs.get(i), state: if (a > 0) "accepted" else "declined", granted: a, yen: a }),
    drafts' = drafts, half' = half, unseen' = unseen,
  }
  // 求めた人が、求めを一つ選び、領収書のうちその支払いの分を書き始める。
  action write(w: int, i: int, p: int): bool = all {
    not(drafts.get(w).on), reqs.get(i).turn < 2,
    drafts' = drafts.set(w, { on: true, req: i, part: p, seen: reqs.get(i).turn, others: reqs.get(3 - i).part }),
    reqs' = reqs, half' = half, unseen' = unseen,
  }
  action commit(d: Design, w: int): bool = {
    val x = drafts.get(w)
    val q = reqs.get(x.req)
    val others = if (d.rereads) reqs.get(3 - x.req).part else x.others
    val ok = (d.compares implies q.turn == x.seen) and x.part + others <= RECEIPT
    all {
      x.on, drafts' = drafts.set(w, NO_DRAFT),
      reqs' = if (ok) reqs.set(x.req, { ...q, state: "receipt", part: x.part, turn: q.turn + 1, yen: if (d.together) x.part else q.yen }) else reqs,
      half' = if (ok and not(d.together)) half.union(Set(x.req)) else half,
      unseen' = (unseen or (ok and q.turn != x.seen)),
    }
  }
  action finishHalf(i: int): bool = all { half.contains(i), half' = half.exclude(Set(i)), reqs' = reqs.set(i, { ...reqs.get(i), yen: reqs.get(i).part }), drafts' = drafts, unseen' = unseen }
  action stop(w: int): bool = all { drafts.get(w).on, drafts' = drafts.set(w, NO_DRAFT), reqs' = reqs, half' = half, unseen' = unseen }
  action stutter = all { reqs' = reqs, drafts' = drafts, half' = half, unseen' = unseen }
  action stepBy(d: Design): bool = {
    nondet i = REQUESTS.oneOf()
    nondet w = WRITERS.oneOf()
    any {
      { nondet a = Set(0, 1, 2).oneOf() answer(i, a) }, { nondet p = Set(1, 2, 3).oneOf() write(w, i, p) }, commit(d, w), finishHalf(i), stop(w), stutter,
    }
  }

  action step = stepBy(ALL)
  val withinReceipt = reqs.get(1).part + reqs.get(2).part <= RECEIPT
  val amountFollows = REQUESTS.forall(i => reqs.get(i).yen == (if (reqs.get(i).state == "receipt") reqs.get(i).part else reqs.get(i).granted))
  val partAsSeen = not(unseen)

  // 二つの画面で、本に2、図録に2を同時に書く。後から確定するほうを拒む。
  run bothAtOnceTest = init.then(write(1, 1, 2)).then(write(2, 2, 2)).then(commit(ALL, 1)).then(commit(ALL, 2)).expect(reqs.get(1).yen == 2 and reqs.get(2).state == "waiting")
  // 二つとも認めた後に、一件ずつ分を書く。
  run splitTest = init.then(answer(1, 2)).then(answer(2, 2)).then(write(1, 1, 2)).then(commit(ALL, 1)).then(write(1, 2, 1)).then(commit(ALL, 1)).expect(reqs.get(1).yen == 2 and reqs.get(2).yen == 1)
  // 片方の分だけを書いて終える。残りは、どの支払いにも入らない。
  run restIsLeftTest = init.then(answer(2, 2)).then(write(1, 1, 1)).then(commit(ALL, 1)).expect(reqs.get(1).yen == 1 and reqs.get(2).yen == 2 and reqs.get(2).part == 0)
  // 同じ求めの分を、二つの画面で書き直す。先に確定したほうだけが残る。
  run rewrittenTest = init.then(write(1, 1, 3)).then(write(2, 1, 1)).then(commit(ALL, 2)).then(commit(ALL, 1)).expect(reqs.get(1).yen == 1)
}
