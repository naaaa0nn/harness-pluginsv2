// 取り消しと、異議を認めた知らせが行き違うとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「取り消された受け取りの知らせ.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module reversed_payment_before {
  type State = {
    upheld: bool,              // カード会社の側で、異議が認められた
    row: bool,                 // 取り消しの行を残した
    outcome: bool,             // 行に、異議が認められたと残した
    heard: bool,               // 異議を認めた知らせを、一度でも受け取った（検査のためだけに持つ）
    mailed: bool,              // 貸す人に知らせが届いた
    told: bool,                // 知らせたと残した
    answers: List[int],        // 売上の答え。減った合計を持つ
    statements: List[int],     // 支払明細に載せた差
    reading: int -> bool,      // 知らせる処理が、引いてよいと読んだ
  }
  pure val BOTH: Set[int] = Set(1, 2)
  var s: State
  action init = s' = { upheld: false, row: false, outcome: false, heard: false, mailed: false, told: false, answers: List(), statements: List(), reading: BOTH.mapBy(p => false) }
  pure def lastOf(xs: List[int]): int = if (xs.length() == 0) 0 else xs[xs.length() - 1]
  pure def sum(xs: List[int]): int = xs.foldl(0, (n, x) => n + x)

  action uphold = s' = { ...s, upheld: true }
  // 取り消しの知らせが届く。もう行があれば、何も変えない。
  action receiveReversal = s' = { ...s, row: true }
  // 異議を認めた知らせが届く。引いた後なら、戻す答えを一緒に残す。
  action receiveUpheld = all { s.upheld, s' = if (s.outcome) s else { ...s, row: true, outcome: true, heard: true, answers: if (s.told) s.answers.append(0) else s.answers } }
  action read(p: int): bool = all { not(s.reading.get(p)), s.row, not(s.told), not(s.outcome), s' = { ...s, reading: s.reading.set(p, true) } }
  action mail(p: int): bool = all { s.reading.get(p), s' = { ...s, mailed: true } }
  action crash(p: int): bool = all { s.reading.get(p), s' = { ...s, reading: s.reading.set(p, false) } }
  // 知らせたことと、減った売上の答えを、一緒に残す。引いてよいかは、確定する時に読み直す。
  action commitWith(p: int, allowed: bool, total: int): bool = all {
    s.reading.get(p), s.mailed, s.answers.length() < 4,
    s' = { ...s, reading: s.reading.set(p, false), told: s.told or allowed, answers: if (allowed) s.answers.append(total) else s.answers },
  }
  action commit(p: int): bool = commitWith(p, not(s.told) and not(s.outcome), -1)
  action close = all { s.statements.length() < 3, s' = { ...s, statements: s.statements.append(lastOf(s.answers) - sum(s.statements)) } }
  action others(p: int): bool = any { uphold, read(p), mail(p), crash(p), close }
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet p = BOTH.oneOf()
    any { others(p), receiveReversal, receiveUpheld, commit(p) }
  }

  val deductedOnce = sum(s.statements) == 0 or sum(s.statements) == -1
  val toldFirst = lastOf(s.answers) < 0 or sum(s.statements) < 0 implies s.mailed
  val toldMeansDeducted = s.told and not(s.outcome) implies lastOf(s.answers) == -1
  val upheldIsRestored = s.heard implies lastOf(s.answers) == 0

  // 引いてよいかを、読んだ時のまま使う。
  action stepTellAsRead = { nondet p = BOTH.oneOf() any { others(p), receiveReversal, receiveUpheld, commitWith(p, true, -1) } }
  // 減った合計ではなく、前の答えからさらに減らした額を残す。
  action stepAddAgain = { nondet p = BOTH.oneOf() any { others(p), receiveReversal, receiveUpheld, commitWith(p, not(s.outcome), lastOf(s.answers) - 1) } }
  // 後から届いた取り消しの知らせで、異議が認められた行を書き換える。
  action overwrite = s' = { ...s, row: true, outcome: false, told: if (s.outcome) false else s.told }
  action stepOldNoticeWins = { nondet p = BOTH.oneOf() any { others(p), overwrite, receiveUpheld, commit(p) } }
  // 知らせたことだけを先に残し、減った売上の答えは後で残す。
  action toldOnly(p: int): bool = all { s.reading.get(p), s.mailed, s' = { ...s, reading: s.reading.set(p, false), told: true } }
  action stepToldApart = { nondet p = BOTH.oneOf() any { others(p), receiveReversal, receiveUpheld, commit(p), toldOnly(p) } }
  // 取り消しの知らせが届いた時に、貸す人へ知らせる前に引く。
  action deductAtOnce = s' = if (s.row) s else { ...s, row: true, answers: s.answers.append(-1) }
  action stepDeductFirst = { nondet p = BOTH.oneOf() any { others(p), deductAtOnce, receiveUpheld } }
}
