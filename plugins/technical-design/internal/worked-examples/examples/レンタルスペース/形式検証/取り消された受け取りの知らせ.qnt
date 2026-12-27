// カード会社の取り消しと、異議を認めた知らせが、遅れ、入れ替わり、二度届き、貸す人への知らせと締めが重なっても、一度だけ引き、認められたら戻すか。
// 確かめる決まりと、性質の名前：
//   題材の説明 RULE-27  deductedOnce、toldFirst、toldMeansDeducted、upheldIsRestored
//
// 一つの受け取りが、一度だけ取り消される。引く額は1である。異議は、後で認められることがある。
// 貸す人への知らせは、送った後、送れたと残す前に止まることがある。知らせを送る処理は、読む一歩と確定する一歩に分け、二つまで重なる。
// 締めは、いちばん後の売上の答えと、前の支払明細との差を載せる。
// 捨てたもの：利用料の取り消し（売上を変えない）、一部だけの取り消し、金額の端数。締めは三回までである。
//
//   quint verify "取り消された受け取りの知らせ.qnt" --backend=tlc --invariants deductedOnce toldFirst toldMeansDeducted upheldIsRestored
//   quint test "取り消された受け取りの知らせ.qnt"
module reversed_payment {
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
  action step = {
    nondet p = BOTH.oneOf()
    any { others(p), receiveReversal, receiveUpheld, commit(p) }
  }

  val deductedOnce = sum(s.statements) == 0 or sum(s.statements) == -1
  val toldFirst = lastOf(s.answers) < 0 or sum(s.statements) < 0 implies s.mailed
  val toldMeansDeducted = s.told and not(s.outcome) implies lastOf(s.answers) == -1
  val upheldIsRestored = s.heard implies lastOf(s.answers) == 0

  // 前件に届く例
  // 知らせてから引き、異議が認められて戻す。
  run restoredTest = init.then(receiveReversal).then(read(1)).then(mail(1)).then(commit(1)).then(close).then(uphold).then(receiveUpheld).then(close).expect(s.statements == List(-1, 1))
  // 異議を認めた知らせが、取り消しの知らせより先に届く。
  run upheldFirstTest = init.then(uphold).then(receiveUpheld).then(receiveReversal).then(read(1).fail())
  // 知らせを送った後、残す前に、異議が認められる。
  run upheldWhileTellingTest = init.then(receiveReversal).then(read(1)).then(mail(1)).then(uphold).then(receiveUpheld).then(commit(1)).expect(lastOf(s.answers) == 0)
  // 二つの処理が、どちらも知らせてから残そうとする。
  run bothTellTest = init.then(receiveReversal).then(read(1)).then(read(2)).then(mail(1)).then(commit(1)).then(commit(2)).expect(s.answers.length() == 1)
}
