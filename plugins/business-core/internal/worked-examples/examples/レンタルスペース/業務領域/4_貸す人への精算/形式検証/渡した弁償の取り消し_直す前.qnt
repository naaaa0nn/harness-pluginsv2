// 渡した弁償の取り消しで、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「渡した弁償の取り消し.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module reversed_damage_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = {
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

  action closing(n: int): bool = any { arrive(n), cutoff, close, skip, stutter }
  action early = any { bear, spread }
  // 取り消された額を、いまの合計からではなく、知らせが届くたびに引く。
  action stepPerNotice = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, tell, early, closing(n), all { s.rows.length() > 0, s.rows.length() < 4, n <= s.events, isReversal(n), s' = { ...s, seen: s.seen.union(Set(n)), heard: larger(s.heard, n), rows: s.rows.append(0 - AMOUNT), lists: s.lists.append(s.answers.length()) } } }
  }
  // 知らせを、届いた順に使う。
  action stepArrivalOrder = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, tell, early, closing(n), all { n <= s.events, s' = { ...s, seen: s.seen.union(Set(n)), heard: n } } }
  }
  // 払い終えた弁償は、後から取り消されても引かない。
  action stepPaidIsFinal = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, hear(n), tell, early, arrive(n), cutoff, skip, stutter, closeWith(t => if (total(t.rows) > 0) 0 else rowOf(t, listedAnswer(t))) }
  }
  // 異議が認められても、戻さない。
  action stepNoRestore = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, hear(n), early, closing(n), all { s.told != s.heard, s' = if (isReversal(s.heard)) answered({ ...s, told: s.heard }) else { ...s, told: s.heard } } }
  }
  // 貸す人に知らせる前に、取り消された額を答える。
  action stepAnswerFirst = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, tell, early, closing(n), all { n <= s.events, s' = answered({ ...s, seen: s.seen.union(Set(n)), heard: larger(s.heard, n) }) } }
  }
  // 早瀬が引かないと決めた残りを、後の締めで引かない。
  action stepForgetRest = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, hear(n), tell, early, arrive(n), cutoff, skip, stutter, closeWith(t => if (total(t.rows) == 1) 0 else rowOf(t, listedAnswer(t))) }
  }
  // 運営が負うと決めた分と、異議が認められた分を、別々に足す。
  action stepAddBoth = {
    nondet n = 1.to(EVENTS + 2).oneOf()
    any { cardChanges, hear(n), tell, early, arrive(n), cutoff, skip, stutter, closeWith(t => if (t.borne and t.told == 2 and total(t.rows) == AMOUNT) AMOUNT else rowOf(t, listedAnswer(t))) }
  }
}
