// 明細の取り込み、返金、分け方の決定、締めることが重なり、送り直しや遅れた処理が混ざっても、締めた内容と立替への答えが、残した事実と合うか。
// 性質と、もとになる決まり：
//   answerFits     [払い元の答え](../題材の説明.md#立替)。立替への答えは、残した知らせから求めた答えと同じである
//   closedAsSeen   [見た内容の確認](../題材の説明.md#知らせと支払い)、[締めた内容と申告との差](../題材の説明.md#締めと申告)。締めた内容は、槙野が見た内容である
//   closedAsFacts  [決まるまでの金額と返金](../題材の説明.md#知らせと支払い)、[締めた内容と申告との差](../題材の説明.md#締めと申告)。締めた内容は、確定した時の事実から求めた額と、残っている件である
//   decidedAsSeen  [見た内容の確認](../題材の説明.md#知らせと支払い)。分け方は、槙野が見た支払いの金額と、前の分け方のままの時だけ決まる
//   closedOnce     [応答の消失と送り直し](../全体.md#一つずつ確定する)。一度の締める操作は、締めた内容を一つだけ増やす
//
// 支払いは一件で、領収書の額は3。カードの確定が届くと2に下がり、払い元が「事業のお金」に決まる。返金は1。
// どの操作も、画面で見る、処理が始まる（ロックを待つ）、確定する、の順に進む。待つ間に、ほかの操作が何件でも確定する。
// 画面があきらめて送り直した後に、前の処理が遅れて確定することもある。どこでも止まりうる。
// 捨てたもの：同じ支払いのまとめ方（[知らせのまとめ方](../形式検証/検証の記録.md#届いた知らせを三つのパターンでまとめる)）、明細の受け取り位置（[明細の取り寄せ](../形式検証/検証の記録.md#明細の取り寄せが途中で止まるか二つ重なる)）、復元（[復元と再開](../形式検証/検証の記録.md#データベースを過去の時点へ戻した後に再開する)）。
//
//   quint verify "取り込みと決定と締めの重なり.qnt" --backend=tlc --invariants answerFits closedAsSeen closedAsFacts decidedAsSeen closedOnce → 違反なし
//   quint test "取り込みと決定と締めの重なり.qnt" → 重なりが起きる例
module ingest_decide_close {
  // どの仕組みを当てるか。
  //   rereads    [ロック後の読み直し](../全体.md#一つずつ確定する)。ロックを待った後に、最新の事実を読み直す。偽なら、待ち始めた時に読んだ値を使う
  //   together   [一括確定](../全体.md#一つずつ確定する)。知らせ、金額、立替への答えを、一度に確定する
  //   compares   見た内容の番号と比べる
  //   uniqueKey  同じ操作の番号に、初回の結果を返す
  type Design = { rereads: bool, together: bool, compares: bool, uniqueKey: bool }
  pure val ALL: Design = { rereads: true, together: true, compares: true, uniqueKey: true }
  // amount 支払いの金額。card カードの確定が届いた。decided 事業分に決めた額で、0 は決めていない。refund 返金の額
  type Facts = { amount: int, card: bool, decided: int, turn: int, refund: int }
  type Sum = { yen: int, left: int }        // 経費の額と、残っている件の数
  // 処理。key は操作の番号で、送り直しは同じ番号を持つ。seen は画面で見た事実、read は待ち始めた時の事実
  type Job = { on: bool, what: str, key: int, seen: Facts, read: Facts }
  pure val JOBS: Set[int] = Set(1, 2)
  pure val FIRST: Facts = { amount: 3, card: false, decided: 0, turn: 0, refund: 0 }
  pure val IDLE: Job = { on: false, what: "", key: 0, seen: FIRST, read: FIRST }
  var f: Facts
  var answer: str               // 立替への答え
  var half: bool                // 知らせと金額だけを確定し、答えをまだ直していない
  var jobs: int -> Job
  var used: int                 // 使った操作の番号
  var done: Set[int]            // 結果を残した番号
  var closings: int             // 締めた内容の数
  var closers: Set[int]         // 締めた内容を増やした番号（検査のためだけに持つ）
  var bad: Set[str]             // 起きた違反（検査のためだけに持つ）

  pure def payer(x: Facts): str = if (x.card) "事業のお金" else "払い元が未定"
  // 決めた額が金額と同じ時だけ数え、元の支払いが決まらない返金は、引かずに残っている件に数える。
  pure def sumOf(x: Facts): Sum = {
    val counts = x.decided == x.amount
    { yen: if (counts) x.amount else 0, left: (if (counts) 0 else 1) + (if (x.refund > 0) 1 else 0) }
  }
  action init = all {
    f' = FIRST, answer' = "払い元が未定", half' = false, jobs' = JOBS.mapBy(_ => IDLE), used' = 0, done' = Set(), closings' = 0, closers' = Set(), bad' = Set(),
  }
  // 槙野が画面を見て、決めるか、締める。
  action ask(j: int, what: str): bool = all {
    not(jobs.get(j).on), used < 3, jobs' = jobs.set(j, { on: true, what: what, key: used + 1, seen: f, read: f }), used' = used + 1,
    f' = f, answer' = answer, half' = half, done' = done, closings' = closings, closers' = closers, bad' = bad,
  }
  // 応答が無いので、画面が同じ番号で送り直す。前の処理は、まだ動いているかもしれない。
  action sendAgain(j: int, k: int): bool = all {
    j != k, jobs.get(j).on, not(jobs.get(k).on), jobs' = jobs.set(k, { ...jobs.get(j), read: f }),
    f' = f, answer' = answer, half' = half, used' = used, done' = done, closings' = closings, closers' = closers, bad' = bad,
  }
  // 処理が、ロックを得て確定する。
  action finish(d: Design, j: int): bool = {
    val w = jobs.get(j)
    val now = if (d.rereads) f else w.read
    val again = d.uniqueKey and done.contains(w.key)
    val okDecide = d.compares implies (now.amount == w.seen.amount and now.turn == w.seen.turn)
    val okClose = d.compares implies sumOf(now) == sumOf(w.seen)
    val next2 = { ...f, decided: w.seen.amount, turn: f.turn + 1 }
    all {
      w.on, jobs' = jobs.set(j, IDLE), answer' = answer, half' = half, used' = used, done' = done.union(Set(w.key)),
      if (again) all { f' = f, closings' = closings, closers' = closers, bad' = bad }
      else if (w.what == "決める") all {
        f' = if (okDecide) next2 else f, closings' = closings, closers' = closers,
        bad' = if (okDecide and (f.amount != w.seen.amount or f.turn != w.seen.turn)) bad.union(Set("決定")) else bad,
      } else all {
        f' = f, closings' = if (okClose) closings + 1 else closings, closers' = if (okClose) closers.union(Set(w.key)) else closers,
        bad' = bad.union(if (okClose and sumOf(now) != sumOf(w.seen)) Set("見た内容") else Set()).union(if (okClose and sumOf(now) != sumOf(f)) Set("事実") else Set()),
      },
    }
  }
  action stop(j: int): bool = all {
    jobs.get(j).on, jobs' = jobs.set(j, IDLE),
    f' = f, answer' = answer, half' = half, used' = used, done' = done, closings' = closings, closers' = closers, bad' = bad,
  }
  // カードの確定が届く。金額が2に下がり、答えが決まる。一度に確定しないなら、答えは後になる。
  action ingest(d: Design): bool = all {
    not(f.card), f' = { ...f, card: true, amount: 2 }, answer' = if (d.together) "事業のお金" else answer, half' = not(d.together),
    jobs' = jobs, used' = used, done' = done, closings' = closings, closers' = closers, bad' = bad,
  }
  action finishHalf = all { half, half' = false, answer' = payer(f), f' = f, jobs' = jobs, used' = used, done' = done, closings' = closings, closers' = closers, bad' = bad }
  action refunded = all {
    f.refund == 0, f' = { ...f, refund: 1 }, answer' = answer, half' = half, jobs' = jobs, used' = used, done' = done, closings' = closings, closers' = closers, bad' = bad,
  }
  action stutter = all { f' = f, answer' = answer, half' = half, jobs' = jobs, used' = used, done' = done, closings' = closings, closers' = closers, bad' = bad }
  action stepBy(d: Design): bool = {
    nondet j = JOBS.oneOf()
    any {
      { nondet what = Set("決める", "締める").oneOf() ask(j, what) }, { nondet k = JOBS.oneOf() sendAgain(j, k) }, finish(d, j), stop(j), ingest(d), finishHalf, refunded, stutter,
    }
  }

  action step = stepBy(ALL)
  val answerFits = answer == payer(f)
  val closedAsSeen = not(bad.contains("見た内容"))
  val closedAsFacts = not(bad.contains("事実"))
  val decidedAsSeen = not(bad.contains("決定"))
  val closedOnce = closings == closers.size()

  // 締める処理が待つ間に、確定が届く。拒む。
  run cardWhileClosingTest = init.then(ask(1, "決める")).then(finish(ALL, 1)).then(ask(1, "締める")).then(ingest(ALL)).then(finish(ALL, 1)).expect(closings == 0 and answer == "事業のお金")
  // 決めている間に、返金が届く。決定は成り立ち、返金は残っている件になる。
  run refundWhileDecidingTest = init.then(ask(1, "決める")).then(refunded).then(finish(ALL, 1)).expect(sumOf(f) == { yen: 3, left: 1 })
  // 送り直した後に、前の処理も遅れて確定する。一つだけ増える。
  run lateJobTest = init.then(ask(1, "締める")).then(sendAgain(1, 2)).then(finish(ALL, 2)).then(finish(ALL, 1)).expect(closings == 1)
}
