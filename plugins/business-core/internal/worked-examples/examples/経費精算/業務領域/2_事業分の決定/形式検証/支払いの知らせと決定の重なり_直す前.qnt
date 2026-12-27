// 分け方を決めている間に、支払いが変わるか分かれても、同じお金を二度数えず、新しい決定を古い決定で消さないか（条件を外したもの）。
// 確かめる決まり、性質、捨てたものは「支払いの知らせと決定の重なり.qnt」と同じである。そこから、条件を一つずつ外した形を並べる。
//
//   quint verify "支払いの知らせと決定の重なり_直す前.qnt" --backend=tlc --step=stepArrivalOrder --invariants wholeAndPartsNotBoth
//     → 違反。分かれた後に古い知らせが届くと、分かれる前の支払いが戻り、二度数える。
//   同じく --step=stepPieceByPiece --invariants wholeAndPartsNotBoth
//     → 違反。分かれた後の支払いだけが先に届くと、分かれる前の支払いと両方を数える。
//   同じく --step=stepStalePayment --invariants settledNotMoreIfAllCounted
//     → 違反。無くなった支払いや、金額の違う決定を数える。
//   同じく --step=stepBlind --invariants noDecisionLost
//     → 違反。先に確定した決定が、それを見ていない決定で消える。
//   同じく --step=stepStalePayment --invariants settledNotMore wholeAndPartsNotBoth
//     → 違反なし。内訳の合計が金額と違う支払いを数えなければ、確定する時に確かめなくても、多くは数えない。
module notice_and_decision_before {
  pure val PAYMENTS: Set[int] = Set(1, 2, 3)
  pure val DEVICES: Set[int] = Set(1, 2)

  // no は、受け入れた知らせの番号。0は、まだ何も届いていないことを表す。
  type Known = { no: int, yen: int, alive: bool }
  type Decision = { times: int, yen: int }                     // times は決めた回数、yen は内訳の合計
  type Draft = { payment: int, seen: Known, times: int }        // payment が0なら、決めている途中でない
  // 支払い1の一度の変化。alive が false で parts が true なら分かれた、どちらも false なら消えた。
  type Change = { yen: int, alive: bool, parts: bool }
  var log: List[Change]                                        // 送られた知らせ。並びの何番目かが、知らせの番号になる
  var known: int -> Known
  var decisions: int -> Decision
  var drafts: int -> Draft
  var lost: bool                                               // 検査のための補助変数：見ていない決定を消したか

  // 知らせ n が伝える、支払い p の内容。2円なら1円と1円に、3円なら2円と1円に分かれる。
  def content(n: int, p: int): Known = {
    val c = log[n - 1]
    if (p == 1) { no: n, yen: c.yen, alive: c.alive }
    else { no: n, yen: if (p == 2) c.yen - 1 else 1, alive: true }
  }
  def about(n: int): Set[int] = if (log[n - 1].parts) PAYMENTS else Set(1)

  action init = all {
    log' = [{ yen: 3, alive: true, parts: false }], known' = PAYMENTS.mapBy(_ => { no: 0, yen: 0, alive: false }),
    decisions' = PAYMENTS.mapBy(_ => { times: 0, yen: 0 }),
    drafts' = DEVICES.mapBy(_ => { payment: 0, seen: { no: 0, yen: 0, alive: false }, times: 0 }), lost' = false,
  }
  val now = log[log.length() - 1]
  action rest = all { known' = known, decisions' = decisions, drafts' = drafts, lost' = lost }
  action send(c: Change): bool = all { log.length() < 4, log' = log.append(c), rest }
  action correctAmount = all { now.alive, send({ ...now, yen: 5 - now.yen }) }
  action vanish = all { now.alive, send({ ...now, alive: false }) }
  action comeBack(yen: int): bool = all { not(now.alive), not(now.parts), send({ yen: yen, alive: true, parts: false }) }
  action split = all { now.alive, send({ ...now, alive: false, parts: true }) }
  // 送られた知らせのどれかが届く。支払いごとに、番号が今より新しいときだけ受け入れる。分かれた知らせは、一度に受け入れる。
  action receive(n: int): bool = all {
    n <= log.length(),
    known' = PAYMENTS.mapBy(p => if (about(n).contains(p) and n > known.get(p).no) content(n, p) else known.get(p)),
    log' = log, decisions' = decisions, drafts' = drafts, lost' = lost,
  }
  action read(d: int, p: int): bool = all {
    drafts.get(d).payment == 0, known.get(p).alive,
    drafts' = drafts.set(d, { payment: p, seen: known.get(p), times: decisions.get(p).times }),
    log' = log, known' = known, decisions' = decisions, lost' = lost,
  }
  // 支払いの内容と、決めた回数が、読んだ時のままのときだけ確定する。
  action confirm(d: int): bool = {
    val p = drafts.get(d).payment
    all {
      p > 0,
      if (known.get(p) == drafts.get(d).seen and decisions.get(p).times == drafts.get(d).times) all {
        decisions' = decisions.set(p, { times: decisions.get(p).times + 1, yen: drafts.get(d).seen.yen }),
        lost' = (lost or decisions.get(p).times != drafts.get(d).times),
      } else all { decisions' = decisions, lost' = lost },
      drafts' = drafts.setBy(d, x => { ...x, payment: 0 }), log' = log, known' = known,
    }
  }
  action stutter = all { log' = log, known' = known, decisions' = decisions, drafts' = drafts, lost' = lost }
  action step = {
    nondet n = Set(1, 2, 3, 4).oneOf()
    nondet yen = Set(2, 3).oneOf()
    nondet d = DEVICES.oneOf()
    nondet p = PAYMENTS.oneOf()
    any { correctAmount, vanish, comeBack(yen), split, receive(n), all { decisions.get(p).times < 3, read(d, p) }, confirm(d), stutter }
  }

  // 経費に数えるのは、いまある支払いのうち、内訳の合計が金額と等しいものだけである。
  def counts(p: int): bool = known.get(p).alive and decisions.get(p).times > 0 and decisions.get(p).yen == known.get(p).yen
  val counted = PAYMENTS.filter(p => counts(p)).fold(0, (a, p) => a + decisions.get(p).yen)
  val paid = if (now.alive or now.parts) now.yen else 0
  val settledNotMore = known.get(1).no == log.length() implies counted <= paid
  val wholeAndPartsNotBoth = not(counts(1) and (counts(2) or counts(3)))
  val noDecisionLost = not(lost)

  // 案1：知らせを、届いた順にそのまま受け入れる。
  action receiveAny(n: int): bool = all {
    n <= log.length(),
    known' = PAYMENTS.mapBy(p => if (about(n).contains(p)) content(n, p) else known.get(p)),
    log' = log, decisions' = decisions, drafts' = drafts, lost' = lost,
  }
  action stepArrivalOrder = {
    nondet n = Set(1, 2, 3, 4).oneOf()
    nondet yen = Set(2, 3).oneOf()
    nondet d = DEVICES.oneOf()
    nondet p = PAYMENTS.oneOf()
    any { correctAmount, vanish, comeBack(yen), split, receiveAny(n), all { decisions.get(p).times < 3, read(d, p) }, confirm(d), stutter }
  }

  // 案2：分かれたことを、支払いごとの別々の知らせとして受け入れる。
  action receiveOne(n: int, p: int): bool = all {
    n <= log.length(), about(n).contains(p), n > known.get(p).no,
    known' = known.set(p, content(n, p)),
    log' = log, decisions' = decisions, drafts' = drafts, lost' = lost,
  }
  action stepPieceByPiece = {
    nondet n = Set(1, 2, 3, 4).oneOf()
    nondet yen = Set(2, 3).oneOf()
    nondet d = DEVICES.oneOf()
    nondet p = PAYMENTS.oneOf()
    any { correctAmount, vanish, comeBack(yen), split, receiveOne(n, p), all { decisions.get(p).times < 3, read(d, p) }, confirm(d), stutter }
  }

  // 案3：確定する時に、支払いが読んだ時のままかを確かめず、決めた支払いはすべて数える。
  action confirmStalePayment(d: int): bool = {
    val p = drafts.get(d).payment
    all {
      p > 0,
      if (decisions.get(p).times == drafts.get(d).times)
        decisions' = decisions.set(p, { times: decisions.get(p).times + 1, yen: drafts.get(d).seen.yen })
      else decisions' = decisions,
      drafts' = drafts.setBy(d, x => { ...x, payment: 0 }), log' = log, known' = known, lost' = lost,
    }
  }
  action stepStalePayment = {
    nondet n = Set(1, 2, 3, 4).oneOf()
    nondet yen = Set(2, 3).oneOf()
    nondet d = DEVICES.oneOf()
    nondet p = PAYMENTS.oneOf()
    any { correctAmount, vanish, comeBack(yen), split, receive(n), all { decisions.get(p).times < 3, read(d, p) }, confirmStalePayment(d), stutter }
  }
  val settledNotMoreIfAllCounted = known.get(1).no == log.length() implies
    PAYMENTS.filter(p => decisions.get(p).times > 0).fold(0, (a, p) => a + decisions.get(p).yen) <= paid

  // 案4：確定する時に、ほかの決定が先に入っていないかを確かめない。
  action confirmBlind(d: int): bool = {
    val p = drafts.get(d).payment
    all {
      p > 0,
      if (known.get(p) == drafts.get(d).seen) all {
        decisions' = decisions.set(p, { times: decisions.get(p).times + 1, yen: drafts.get(d).seen.yen }),
        lost' = (lost or decisions.get(p).times != drafts.get(d).times),
      } else all { decisions' = decisions, lost' = lost },
      drafts' = drafts.setBy(d, x => { ...x, payment: 0 }), log' = log, known' = known,
    }
  }
  action stepBlind = {
    nondet n = Set(1, 2, 3, 4).oneOf()
    nondet yen = Set(2, 3).oneOf()
    nondet d = DEVICES.oneOf()
    nondet p = PAYMENTS.oneOf()
    any { correctAmount, vanish, comeBack(yen), split, receive(n), all { decisions.get(p).times < 3, read(d, p) }, confirmBlind(d), stutter }
  }
}
