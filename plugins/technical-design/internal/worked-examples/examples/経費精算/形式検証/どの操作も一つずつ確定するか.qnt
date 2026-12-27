// 順で結果が変わる操作が重なり、送り直され、遅れて確定しても、一つずつ順に行ったのと同じ結果になるか。
// 性質と、もとになる決まり：
//   asIfOneByOne   [ロック後の読み直し](../全体.md#一つずつ確定する)、[一括確定](../全体.md#一つずつ確定する)。残った二つの値は、確定した操作を、確定した順に一つずつ行った結果と同じである
//   eachKeyOnce    [同じ操作の送り直し](../題材の説明.md#立替)、[応答の消失と送り直し](../全体.md#一つずつ確定する)。同じ番号の操作は、一度だけ行われる
//   replyIsFirst   [応答の消失と送り直し](../全体.md#一つずつ確定する)。画面が受け取る答えは、その番号の初回の結果である
//
// 業務の側の検証は、「一つの操作は、いまの事実で、すべてが一度に確定する」ことを前提に置いている。ここでは、その前提を、
// 使い方、分け方、申告、払い方のような、どの操作にも当てはまる形で確かめる。
// 値は二つ（たとえば支払いの金額と、立替への答え）で、いつも一緒に変わる。操作は、足す、二倍にする、1の時だけ0に戻す、の三つで、
// どれも、読んだ値から新しい値を決める。順を入れ替えると、結果が変わる。
// 操作は三つまで、処理は三つまで。処理は、読む、確定する、答えを返す、の順に進み、どこでも止まる。同じ番号の送り直しと、遅れた処理が重なる。
//
//   quint verify "どの操作も一つずつ確定するか.qnt" --backend=tlc --invariants asIfOneByOne eachKeyOnce replyIsFirst → 違反なし
//   quint test "どの操作も一つずつ確定するか.qnt" → 重なりが起きる例
module one_at_a_time {
  // どの仕組みを当てるか。
  //   rereads    [ロック後の読み直し](../全体.md#一つずつ確定する)。ロックを待った後に、最新の値を読み直す
  //   together   [一括確定](../全体.md#一つずつ確定する)。二つの値と、番号ごとの結果を、一度に確定する
  //   uniqueKey  同じ番号の操作に、初回の結果を返す
  type Design = { rereads: bool, together: bool, uniqueKey: bool }
  pure val ALL: Design = { rereads: true, together: true, uniqueKey: true }
  pure val JOBS: Set[int] = Set(1, 2, 3)
  pure val KINDS: Set[str] = Set("足す", "二倍", "戻す")
  type Job = { step: str, key: int, kind: str, read: int, result: int }
  type Entry = { key: int, kind: str }
  pure val IDLE: Job = { step: "", key: 0, kind: "", read: 0, result: 0 }
  var a: int
  var b: int                    // a と同じになるはずの、もう一つの値
  var jobs: int -> Job
  var issued: int -> str        // 番号ごとの操作。"" は、まだ使っていない
  var results: int -> int       // 番号ごとの、残した結果。-1 は無い
  var history: List[Entry]      // 確定した操作（検査のためだけに持つ）
  var wrongReply: bool          // 初回と違う答えを返した（検査のためだけに持つ）
  var firsts: int -> int        // 番号ごとの、初めに確定した結果（検査のためだけに持つ）

  pure def apply(kind: str, n: int): int = if (kind == "足す") n + 1 else if (kind == "二倍") n * 2 else if (n == 1) 0 else n
  action init = all {
    a' = 0, b' = 0, jobs' = JOBS.mapBy(_ => IDLE), issued' = JOBS.mapBy(_ => ""), results' = JOBS.mapBy(_ => -1), history' = [], wrongReply' = false, firsts' = JOBS.mapBy(_ => -1),
  }
  action keepData = all { a' = a, b' = b, results' = results, history' = history, firsts' = firsts }
  // 新しい操作か、答えの届いていない操作の送り直し。
  action send(j: int, k: int, kind: str): bool = all {
    jobs.get(j).step == "", if (issued.get(k) == "") true else issued.get(k) == kind,
    issued' = issued.set(k, kind), jobs' = jobs.set(j, { step: "待つ", key: k, kind: kind, read: a, result: 0 }), keepData, wrongReply' = wrongReply,
  }
  action commit(d: Design, j: int): bool = {
    val w = jobs.get(j)
    val again = d.uniqueKey and results.get(w.key) >= 0
    val n = apply(w.kind, if (d.rereads) a else w.read)
    all {
      w.step == "待つ", history.length() < 4, wrongReply' = wrongReply, issued' = issued,
      if (again) all { a' = a, b' = b, results' = results, history' = history, firsts' = firsts, jobs' = jobs.set(j, { ...w, step: "確定した", result: results.get(w.key) }) }
      else all {
        a' = n, b' = if (d.together) n else b, results' = results.set(w.key, n), history' = history.append({ key: w.key, kind: w.kind }),
        firsts' = if (firsts.get(w.key) < 0) firsts.set(w.key, n) else firsts,
        jobs' = jobs.set(j, { ...w, step: if (d.together) "確定した" else "半分", result: n }),
      },
    }
  }
  // 一度に確定しないなら、二つめの値は後から書く。
  action second(j: int): bool = all {
    jobs.get(j).step == "半分", b' = jobs.get(j).result, jobs' = jobs.set(j, { ...jobs.get(j), step: "確定した" }),
    a' = a, results' = results, history' = history, firsts' = firsts, issued' = issued, wrongReply' = wrongReply,
  }
  action reply(j: int): bool = {
    val w = jobs.get(j)
    all { w.step == "確定した", wrongReply' = (wrongReply or w.result != firsts.get(w.key)), jobs' = jobs.set(j, IDLE), issued' = issued, keepData }
  }
  action stop(j: int): bool = all { jobs.get(j).step != "", jobs' = jobs.set(j, IDLE), issued' = issued, keepData, wrongReply' = wrongReply }
  action stutter = all { jobs' = jobs, issued' = issued, keepData, wrongReply' = wrongReply }
  action stepBy(d: Design): bool = {
    nondet j = JOBS.oneOf()
    any {
      { nondet k = JOBS.oneOf() nondet kind = KINDS.oneOf() send(j, k, kind) }, commit(d, j), second(j), reply(j), stop(j), stutter,
    }
  }

  action step = stepBy(ALL)
  val serial = history.foldl(0, (n, e) => apply(e.kind, n))
  val asIfOneByOne = a == serial and b == serial
  val eachKeyOnce = JOBS.forall(k => history.select(e => e.key == k).length() <= 1)
  val replyIsFirst = not(wrongReply)

  // 二つの操作が重なる。確定した順に行ったのと同じになる。
  run overlapTest = init.then(send(1, 1, "足す")).then(send(2, 2, "二倍")).then(commit(ALL, 1)).then(commit(ALL, 2)).expect(a == 2 and b == 2)
  // 応答が失われ、送り直す。初回の結果が返る。
  run resendTest = init.then(send(1, 1, "足す")).then(send(2, 1, "足す")).then(commit(ALL, 2)).then(reply(2)).then(commit(ALL, 1)).then(reply(1)).expect(a == 1 and not(wrongReply))
}
