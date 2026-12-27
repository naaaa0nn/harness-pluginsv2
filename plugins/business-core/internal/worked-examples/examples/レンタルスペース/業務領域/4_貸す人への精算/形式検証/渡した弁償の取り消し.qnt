// 貸す人に渡した弁償を、カード会社が後から取り消したとき、次の支払いから一度だけ引き、引く前に知らせ、異議が認められたら戻すか。
// 確かめる決まりと、性質の名前：
//   言い分の食い違いの業務知識「弁償の受け取りが取り消される」               answerIsTrue、toldFirst
//   貸す人への精算の業務知識 状態不変条件2、「破損の行の支払い」             neverTwice、loadedAsAnswered
//   貸す人への精算の業務知識「引くことを、早瀬が一件ずつ決める」             loadedAsAnswered、neverTwice
//
// カード会社の側で起きたこと（events）は、1番が取り消し、2番が異議を認めた、3番がもう一度の取り消し、の順に並ぶ。奇数番が取り消しである。
// 知らせは、遅れ、入れ替わり、二度届く。答えと一覧は、締めに間に合わないこともある。間に合わなければ、その月は外して締める。
// 早瀬は、運営が負うか、この月に引く額を減らすかを、いつでも決められる。いつ、なぜそう決めるかは、人が決めるので写していない。
// 捨てたもの：売上、繰り越し、振込。弁償は一件で、額は2である。繰り越しは「差し引きと請求の重なり.qnt」で調べる。
//
//   quint verify "渡した弁償の取り消し.qnt" --backend=tlc --invariants neverTwice loadedAsAnswered answerIsTrue toldFirst
//   quint test "渡した弁償の取り消し.qnt"
module reversed_damage {
  pure val AMOUNT = 2
  pure val EVENTS = 3
  pure val MONTHS = 4
  type State = {
    events: int,          // カード会社の側で起きたことの数
    heard: int,           // 使っている知らせの番号。0 は、取り消されていない
    seen: Set[int],       // 届いた知らせ
    told: int,            // 貸す人に知らせた、いちばん後の番号
    borne: bool,          // 運営が負うと決めた
    answers: List[int],   // 受け取れた額の答え。並びの順が、何度目か
    arrived: Set[int],    // 届いた答え
    lists: List[int],     // 月ごとの一覧にある、最後の答えが何度目か
    rows: List[int],      // 支払明細の、破損の行
    keep: int,            // 早瀬が、次の締めでは引かないと決めた額
    last: { full: bool, listed: int },  // 最後の締めが、一覧の答えのとおりに載せたか（検査のためだけに持つ）
    untold: bool,         // 貸す人に知らせる前に引いた（検査のためだけに持つ）
  }
  var s: State

  pure def total(xs: List[int]): int = xs.foldl(0, (a, x) => a + x)
  pure def larger(a: int, b: int): int = if (a > b) a else b
  pure def isReversal(n: int): bool = n % 2 == 1
  // いま受け取れている額。運営が負うと決めた分は、受け取れたものとして数える。
  pure def received(n: int, borne: bool): int = if (borne or not(isReversal(n))) AMOUNT else 0
  pure def newest(t: State): int = if (t.answers.length() == 0) 0 else t.answers[t.answers.length() - 1]
  pure def answered(t: State): State = if (received(t.heard, t.borne) == newest(t)) t else { ...t, answers: t.answers.append(received(t.heard, t.borne)) }

  action init = s' = {
    events: 0, heard: 0, seen: Set(), told: 0, borne: false, answers: List(AMOUNT), arrived: Set(1), lists: List(), rows: List(), keep: 0,
    last: { full: false, listed: 0 }, untold: false,
  }
  action cardChanges = all { s.events < EVENTS, s' = { ...s, events: s.events + 1 } }
  // 知らせが届く。番号の新しい方だけを使う。
  action hear(n: int): bool = all { n <= s.events, s' = { ...s, seen: s.seen.union(Set(n)), heard: larger(s.heard, n) } }
  // 貸す人に知らせ、その時に、受け取れた額を答える。
  action tell = all { s.told != s.heard, s' = answered({ ...s, told: s.heard }) }
  // 早瀬が、運営が負うと決める。取り消された分だけに決められる。
  action bear = all { not(s.borne), isReversal(s.told), s.told == s.heard, s' = answered({ ...s, borne: true }) }
  // 早瀬が、次の締めでは、このうち一部を引かないと決める。
  action spread = all { isReversal(s.told), s.keep == 0, s' = { ...s, keep: 1 } }
  action arrive(n: int): bool = all { n <= s.answers.length(), s' = { ...s, arrived: s.arrived.union(Set(n)) } }
  action cutoff = all { s.lists.length() < MONTHS, s.lists.length() == s.rows.length(), s' = { ...s, lists: s.lists.append(s.answers.length()) } }
  // 一覧にある答えで締める。引くときは、早瀬が決めた額を残す。
  pure def rowOf(t: State, a: int): int = {
    val due = a - total(t.rows)
    if (due < 0 - t.keep) due + t.keep else if (due < 0) 0 else due
  }
  action closeWith(row: State => int): bool = all {
    s.lists.length() > s.rows.length(), s.arrived.contains(s.lists[s.rows.length()]),
    val x = row(s)
    s' = { ...s, rows: s.rows.append(x), keep: 0, untold: s.untold or (x < 0 and s.told == 0),
           last: { full: s.keep == 0, listed: s.lists[s.rows.length()] } },
  }
  def listedAnswer(t: State): int = t.answers[t.lists[t.rows.length()] - 1]
  action close = closeWith(t => rowOf(t, listedAnswer(t)))
  // 答えが届かないまま20日になり、この予約を外して締める。
  action skip = all {
    s.lists.length() > s.rows.length(), not(s.arrived.contains(s.lists[s.rows.length()])),
    s' = { ...s, rows: s.rows.append(0), last: { full: false, listed: 0 } },
  }
  action stutter = s' = s
  action step = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, hear(n), tell, bear, spread, arrive(n), cutoff, close, skip, stutter }
  }

  // 渡した額は、いつも、弁償の額より多くも、0より少なくもならない。
  val neverTwice = total(s.rows) >= 0 and total(s.rows) <= AMOUNT
  // 早瀬が分けると決めていない締めでは、渡した額が、一覧にある答えと同じになる。引き忘れも、戻し忘れも無い。
  val loadedAsAnswered = s.last.full implies total(s.rows) == s.answers[s.last.listed - 1]
  // 使っている知らせを貸す人に伝え終えていれば、最後の答えは、カード会社のいちばん後の知らせと、運営が負うかどうかで決まる額である。
  val answerIsTrue = s.told == s.heard implies newest(s) == received(s.seen.fold(0, (a, n) => larger(a, n)), s.borne)
  val toldFirst = not(s.untold)

  // 前件に届く例
  action pay = cutoff.then(close)
  // 渡した弁償が取り消され、知らせてから、次の締めで引く。
  run deductedTest = init.then(pay).then(cardChanges).then(hear(1)).then(tell).then(arrive(2)).then(pay).expect(s.rows == List(2, -2))
  // 異議が認められ、次の締めで戻す。
  run restoredTest = init.then(pay).then(cardChanges).then(hear(1)).then(tell).then(arrive(2)).then(pay).then(cardChanges).then(hear(2)).then(tell).then(arrive(3)).then(pay)
    .expect(s.rows == List(2, -2, 2))
  // 同じ取り消しが、引いた後にもう一度知らされる。
  run heardTwiceTest = init.then(pay).then(cardChanges).then(hear(1)).then(tell).then(arrive(2)).then(pay).then(hear(1)).then(pay).expect(s.rows == List(2, -2, 0) and s.answers.length() == 2)
  // 認められた知らせが先に、取り消しの知らせが後に届く。何も引かない。
  run swappedTest = init.then(pay).then(cardChanges).then(cardChanges).then(hear(2)).then(tell).then(hear(1)).then(pay).expect(s.rows == List(2, 0))
  // 渡す前に取り消される。初めから渡さない。
  run reversedBeforePaidTest = init.then(cardChanges).then(hear(1)).then(tell).then(arrive(2)).then(pay).expect(s.rows == List(0))
  // 早瀬が分けると決め、残りを次の締めで引く。
  run spreadTest = init.then(pay).then(cardChanges).then(hear(1)).then(tell).then(arrive(2)).then(spread).then(pay).then(pay).expect(s.rows == List(2, -1, -1))
  // 引いた後に、運営が負うと決めて戻す。その後で異議が認められても、二度は渡さない。
  run borneThenAcceptedTest = init.then(pay).then(cardChanges).then(hear(1)).then(tell).then(arrive(2)).then(pay).then(bear).then(arrive(3)).then(pay)
    .then(cardChanges).then(hear(2)).then(tell).then(pay).expect(s.rows == List(2, -2, 2, 0))
  // 取り消しの答えが締めに間に合わず、外した後の締めで引く。
  run skippedThenDeductedTest = init.then(pay).then(cardChanges).then(hear(1)).then(tell).then(cutoff).then(skip).then(arrive(2)).then(pay).expect(s.rows == List(2, 0, -2))
}
