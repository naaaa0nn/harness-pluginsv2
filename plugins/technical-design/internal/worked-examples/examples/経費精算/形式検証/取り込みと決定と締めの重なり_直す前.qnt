// 明細の取り込み、返金、分け方の決定、締めることが重なり、送り直しや遅れた処理が混ざっても、締めた内容と立替への答えが、残した事実と合うか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「取り込みと決定と締めの重なり.qnt」にある。
//
//   quint verify "取り込みと決定と締めの重なり_直す前.qnt" --backend=tlc --step=stepNotReread --invariants closedAsFacts decidedAsSeen
//     → 違反。締める処理が待つ間に確定が届いたのに、届く前の額で締めた。分け方も、もう無い金額で決まった。
//   quint verify "取り込みと決定と締めの重なり_直す前.qnt" --backend=tlc --step=stepTwoSteps --invariants answerFits
//     → 違反。金額だけが変わって止まり、カードで払ったのに、答えが「払い元が未定」のまま残った。
//   quint verify "取り込みと決定と締めの重なり_直す前.qnt" --backend=tlc --step=stepNotCompared --invariants closedAsSeen decidedAsSeen
//     → 違反。画面を見た後に返金が届いたのに、槙野が見ていない額で締めた。
//   quint verify "取り込みと決定と締めの重なり_直す前.qnt" --backend=tlc --step=stepNoKey --invariants closedOnce
//     → 違反。送り直した後に、前の処理が遅れて確定し、一度の操作で二回締めた。
module ingest_decide_close_before {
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

  // ロックを待ち始めた時の値のまま確定する。
  action stepNotReread = stepBy({ ...ALL, rereads: false })
  // 知らせと金額を確定した後に、立替への答えを直す。
  action stepTwoSteps = stepBy({ ...ALL, together: false })
  // 見た内容と比べない。
  action stepNotCompared = stepBy({ ...ALL, compares: false })
  // 同じ番号の操作も、新しい操作として確定する。
  action stepNoKey = stepBy({ ...ALL, uniqueKey: false })
  action step = stepNotReread
  val answerFits = answer == payer(f)
  val closedAsSeen = not(bad.contains("見た内容"))
  val closedAsFacts = not(bad.contains("事実"))
  val decidedAsSeen = not(bad.contains("決定"))
  val closedOnce = closings == closers.size()
}
