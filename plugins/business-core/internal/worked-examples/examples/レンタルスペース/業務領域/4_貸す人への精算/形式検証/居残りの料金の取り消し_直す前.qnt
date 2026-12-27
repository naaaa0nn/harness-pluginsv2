// 居残りの料金の取り消しで、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「居残りの料金の取り消し.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module reversed_overstay_before {
  pure val AMOUNT = 2
  pure val EVENTS = 3
  pure val MONTHS = 4
  type State = {
    events: int,          // カード会社の側で起きたことの数
    heard: int,           // 使っている知らせの番号。0 は、取り消されていない
    seen: Set[int],       // 届いた知らせ
    told: int,            // 貸す人に知らせた、いちばん後の番号
    answers: List[int],   // 受け取れた額の答え。並びの順が、何度目か
    arrived: Set[int],    // 届いた答え
    lists: List[int],     // 月ごとの一覧にある、最後の答えが何度目か
    rows: List[int],      // 支払明細の、その予約の行
    last: { full: bool, listed: int },  // 最後の締めが、一覧の答えのとおりに載せたか（検査のためだけに持つ）
    untold: bool,         // 貸す人に知らせる前に引いた（検査のためだけに持つ）
  }
  var s: State

  pure def total(xs: List[int]): int = xs.foldl(0, (a, x) => a + x)
  pure def larger(a: int, b: int): int = if (a > b) a else b
  pure def isReversal(n: int): bool = n % 2 == 1
  // いま受け取れている額。
  pure def received(n: int): int = if (isReversal(n)) 0 else AMOUNT
  pure def newest(t: State): int = if (t.answers.length() == 0) 0 else t.answers[t.answers.length() - 1]
  pure def answered(t: State): State = if (received(t.heard) == newest(t)) t else { ...t, answers: t.answers.append(received(t.heard)) }

  action init = s' = {
    events: 0, heard: 0, seen: Set(), told: 0, answers: List(AMOUNT), arrived: Set(1), lists: List(), rows: List(),
    last: { full: false, listed: 0 }, untold: false,
  }
  action cardChanges = all { s.events < EVENTS, s' = { ...s, events: s.events + 1 } }
  // 知らせが届く。番号の新しい方だけを使う。
  action hear(n: int): bool = all { n <= s.events, s' = { ...s, seen: s.seen.union(Set(n)), heard: larger(s.heard, n) } }
  // 貸す人に知らせ、その時に、受け取れた額を答える。
  action tell = all { s.told != s.heard, s' = answered({ ...s, told: s.heard }) }
  action arrive(n: int): bool = all { n <= s.answers.length(), s' = { ...s, arrived: s.arrived.union(Set(n)) } }
  action cutoff = all { s.lists.length() < MONTHS, s.lists.length() == s.rows.length(), s' = { ...s, lists: s.lists.append(s.answers.length()) } }
  // 一覧にある答えと、前の行の合計との差を載せる。
  pure def rowOf(t: State, a: int): int = a - total(t.rows)
  action closeWith(row: State => int): bool = all {
    s.lists.length() > s.rows.length(), s.arrived.contains(s.lists[s.rows.length()]),
    val x = row(s)
    s' = { ...s, rows: s.rows.append(x), untold: s.untold or (x < 0 and s.told == 0),
           last: { full: true, listed: s.lists[s.rows.length()] } },
  }
  def listedAnswer(t: State): int = t.answers[t.lists[t.rows.length()] - 1]
  action close = closeWith(t => rowOf(t, listedAnswer(t)))
  // 答えが届かないまま20日になり、この予約を外して締める。
  action skip = all {
    s.lists.length() > s.rows.length(), not(s.arrived.contains(s.lists[s.rows.length()])),
    s' = { ...s, rows: s.rows.append(0), last: { full: false, listed: 0 } },
  }
  action stutter = s' = s
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, hear(n), tell, arrive(n), cutoff, close, skip, stutter }
  }

  // 渡した額は、いつも、居残りの料金より多くも、0より少なくもならない。
  val neverTwice = total(s.rows) >= 0 and total(s.rows) <= AMOUNT
  // 答えを使って締めた後は、渡した額が、一覧にある答えと同じになる。引き忘れも、戻し忘れも無い。
  val loadedAsAnswered = s.last.full implies total(s.rows) == s.answers[s.last.listed - 1]
  // 使っている知らせを貸す人に伝え終えていれば、最後の答えは、カード会社のいちばん後の知らせで決まる額である。
  val answerIsTrue = s.told == s.heard implies newest(s) == received(s.seen.fold(0, (a, n) => larger(a, n)))
  val toldFirst = not(s.untold)

  action closing(n: int): bool = any { arrive(n), cutoff, close, skip, stutter }
  // 取り消された額を、いまの合計からではなく、知らせが届くたびに引く。
  action stepPerNotice = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, tell, closing(n), all { s.rows.length() > 0, s.rows.length() < 4, n <= s.events, isReversal(n), s' = { ...s, seen: s.seen.union(Set(n)), heard: larger(s.heard, n), rows: s.rows.append(0 - AMOUNT), lists: s.lists.append(s.answers.length()) } } }
  }
  // 知らせを、届いた順に使う。
  action stepArrivalOrder = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, tell, closing(n), all { n <= s.events, s' = { ...s, seen: s.seen.union(Set(n)), heard: n } } }
  }
  // 払い終えた居残りの料金は、後から取り消されても引かない。
  action stepPaidIsFinal = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, hear(n), tell, arrive(n), cutoff, skip, stutter, closeWith(t => if (total(t.rows) > 0) 0 else rowOf(t, listedAnswer(t))) }
  }
  // 異議が認められても、戻さない。
  action stepNoRestore = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, hear(n), closing(n), all { s.told != s.heard, s' = if (isReversal(s.heard)) answered({ ...s, told: s.heard }) else { ...s, told: s.heard } } }
  }
  // 貸す人に知らせる前に、取り消された額を答える。
  action stepAnswerFirst = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, tell, closing(n), all { n <= s.events, s' = answered({ ...s, seen: s.seen.union(Set(n)), heard: larger(s.heard, n) }) } }
  }
}
