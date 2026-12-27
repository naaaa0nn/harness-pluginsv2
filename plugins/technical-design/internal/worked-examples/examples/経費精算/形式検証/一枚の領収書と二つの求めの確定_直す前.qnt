// 二つの求めに一枚の領収書を出す時、別の画面で同時に分を書いても、合計が領収書を超えないか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「一枚の領収書と二つの求めの確定.qnt」にある。
//
//   quint verify "一枚の領収書と二つの求めの確定_直す前.qnt" --backend=tlc --step=stepNotReread --invariants withinReceipt
//     → 違反。本の分と図録の分を、二つの画面で同時に書いた。どちらも、ほかに書いた分は無いと読んでいたので、合計が領収書を超えた。
//   quint verify "一枚の領収書と二つの求めの確定_直す前.qnt" --backend=tlc --step=stepNotCompared --invariants partAsSeen
//     → 違反。片方の画面で書き直した分に、書き直す前を見ていたもう片方の画面が、重ねて書いた。
//   quint verify "一枚の領収書と二つの求めの確定_直す前.qnt" --backend=tlc --step=stepTwoSteps --invariants amountFollows
//     → 違反。分だけを残して止まり、支払いの金額が、書いた分と違うまま残った。
module receipt_for_two_before {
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

  // ロックの後に、合計を読み直さない。
  action stepNotReread = stepBy({ ...ALL, rereads: false })
  // 見た分と、いまの分を比べない。
  action stepNotCompared = stepBy({ ...ALL, compares: false })
  // 分と支払いの金額を、別々に確定する。
  action stepTwoSteps = stepBy({ ...ALL, together: false })
  action step = stepNotReread
  val withinReceipt = reqs.get(1).part + reqs.get(2).part <= RECEIPT
  val amountFollows = REQUESTS.forall(i => reqs.get(i).yen == (if (reqs.get(i).state == "receipt") reqs.get(i).part else reqs.get(i).granted))
  val partAsSeen = not(unseen)
}
