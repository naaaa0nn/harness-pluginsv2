// 分け方を決めている間に、支払いが変わるか分かれても、同じお金を二度数えず、新しい決定を古い決定で消さないか（直した後）。
// 確かめる決まりと性質：
//   支払いの分け方の業務知識 状態不変条件1、「支払いの知らせを受ける」 → settledNotMore、wholeAndPartsNotBoth
//   支払いの分け方の業務知識「分け方を決める」の拒否条件、事業分の決定の永続化「操作が重なったとき」 → settledNotMore、noDecisionLost
//
// 支払い1は、初め3円である。金額が2円か3円に直る、消える、同じ番号で2円か3円に戻る、支払い2と支払い3に分かれる、のどれかが、合わせて三回まで続く。
// 知らせは、変えた順の番号を持つ。届く順は決まらず、同じ知らせが何度も届く。
// 分け方の決定は、「読む」と「確定する」の二歩に分ける。二つの端末から、同時に決められる。どの決定も、全額を事業分にする。
//
// 捨てたもの：支払いがまとまること（「分け方の引き継ぎ.als」で調べる）、返金、内訳の種類、使い方の変更。
//
//   settledNotMore        最後の知らせまで届けば、経費に数える額は、実際に払った額を超えない。消えたままなら0円である
//   wholeAndPartsNotBoth  分かれる前の支払いと、分かれた後の支払いを、同時に数えない
//   noDecisionLost        ほかの端末の決定を見ないまま、それを消さない
//
//   quint verify "支払いの知らせと決定の重なり.qnt" --backend=tlc --invariants settledNotMore wholeAndPartsNotBoth noDecisionLost → 違反なし
//   quint test "支払いの知らせと決定の重なり.qnt" → 前件に届く例
module notice_and_decision {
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

  // 前件に届く例
  // 普通の順：3円を決め、分かれた後に、二件を決め直す。BDD-BUSINESS-SHARE-004。
  run splitThenDecideTest =
    init.then(receive(1)).then(read(1, 1)).then(confirm(1)).expect(counted == 3)
      .then(split).then(receive(2)).expect(counted == 0)
      .then(read(1, 2)).then(confirm(1)).then(read(1, 3)).then(confirm(1)).expect(counted == 3)
  // 決めている間に、分かれた知らせが届く。決定は拒まれる。BDD-BUSINESS-SHARE-019。
  run splitBetweenTest =
    init.then(receive(1)).then(read(1, 1)).then(split).then(receive(2)).then(confirm(1)).expect(decisions.get(1).times == 0)
  // 分かれた知らせの後に、古い知らせが届く。受け入れない。BDD-BUSINESS-SHARE-021。
  run oldNoticeLateTest =
    init.then(receive(1)).then(read(1, 1)).then(confirm(1)).then(split).then(receive(2)).then(receive(1))
      .expect(not(known.get(1).alive) and counted == 0)
  // 二つの端末が同じ決定を読み、一方が先に決める。後の決定は拒まれる。BDD-BUSINESS-SHARE-020。
  run twoDevicesTest =
    init.then(receive(1)).then(read(1, 1)).then(read(2, 1)).then(confirm(1)).then(confirm(2))
      .expect(decisions.get(1).times == 1 and drafts.get(2).payment == 0)
  // 決めた後に金額が直る。決め直すまで数えない。BDD-BUSINESS-SHARE-003。
  run amountChangedTest =
    init.then(receive(1)).then(read(1, 1)).then(confirm(1)).then(correctAmount).then(receive(2)).expect(counted == 0)
      .then(read(1, 1)).then(confirm(1)).expect(counted == 2)
  // 決めた支払いが消え、同じ番号で戻る。金額が同じなら、前に決めた分け方でまた数える。BDD-BUSINESS-SHARE-029。
  run vanishAndComeBackTest =
    init.then(receive(1)).then(read(1, 1)).then(confirm(1)).then(vanish).then(receive(2)).expect(counted == 0)
      .then(comeBack(3)).then(receive(3)).expect(counted == 3)
  // 違う金額で戻れば、決め直すまで数えない。
  run comeBackOtherAmountTest =
    init.then(receive(1)).then(read(1, 1)).then(confirm(1)).then(vanish).then(comeBack(2)).then(receive(3)).expect(counted == 0)
  // 戻った後に、消えたという古い知らせが届く。受け入れない。
  run oldVanishLateTest =
    init.then(receive(1)).then(read(1, 1)).then(confirm(1)).then(vanish).then(comeBack(3)).then(receive(3)).then(receive(2)).expect(counted == 3)
}
