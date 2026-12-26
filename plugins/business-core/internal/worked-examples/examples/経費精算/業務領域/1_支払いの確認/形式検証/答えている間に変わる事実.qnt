// 読んでから確定するまでに事実が変わっても、まとめ方と立替への答えが、いまの事実と合うか。
module overlap {
  // どの決まりを当てるか。すべて真の ALL が、永続化の条件である。
  //   linksFresh     知らせの行き先を、確定する時点の事実で決める
  //   answersFresh   槙野が見た後に候補が変わっていれば、答えを拒む
  //   payerFresh     立替への答えを、確定する時点の事実で決める
  //   coverTogether  明細と、何日の分まで届いたかを、一緒に確定する
  //   onePerNotice   同じ知らせを、確定する時点で一件だけにする
  //   waitsForCover  明細が届くまで「払い元が未定」と答える
  type Rule = { linksFresh: bool, answersFresh: bool, payerFresh: bool, coverTogether: bool, onePerNotice: bool, waitsForCover: bool }
  pure val ALL: Rule = { linksFresh: true, answersFresh: true, payerFresh: true, coverTogether: true, onePerNotice: true, waitsForCover: true }
  // 1 相良の領収書、2 番号1の明細、3 番号2の明細、4 槙野の領収書
  pure val NOTICES: Set[int] = 1.to(4)
  pure val ABSENT = 0
  pure val WAITING = -1
  // place  知らせの行き先。rows  知らせが何件として残っているか
  // covered  払った日の2日後の分まで、明細が届いているか
  type Facts = { place: int -> int, rows: int -> int, covered: bool }
  type Answer = { no: int, payer: str }
  // 処理。notice が 0 なら、立替の申請に答える処理である。
  type Job = { step: str, seen: Facts, seenAnswers: List[Answer] }

  var ownMoney: bool             // 相良の領収書に「自分のお金で払った」とあるか
  var facts: Facts
  var answers: List[Answer]      // 立替の精算へ伝えた答え
  var jobs: int -> Job           // 1から3は明細の受け取り、4は槙野の領収書、5は立替への最初の答え、6は槙野の答え
  var blind: bool                // 槙野の領収書が見えていないまま、答えが確定したか（検査のためだけに持つ）

  pure def isCard(n: int): bool = n == 2 or n == 3
  pure def inside(f: Facts, p: int): Set[int] = NOTICES.filter(n => f.place.get(n) == p)
  pure def payments(f: Facts): Set[int] = NOTICES.map(n => f.place.get(n)).filter(p => p > 0)
  pure def candidates(f: Facts, n: int): Set[int] = payments(f).filter(p =>
    if (isCard(n)) inside(f, p).exists(m => not(isCard(m))) else not(inside(f, p).exists(m => not(isCard(m)))))
  pure def decide(own: bool, f: Facts, n: int): int = {
    val cs = candidates(f, n)
    if (cs == Set()) n
    else if (cs.size() > 1) WAITING
    else {
      val p = cs.fold(0, (a, x) => x)
      if (isCard(n) and inside(f, p).exists(m => isCard(m))) WAITING
      else if (isCard(n) and own and inside(f, p).contains(1)) WAITING
      else if (NOTICES.exists(m => m != n and isCard(m) and isCard(n) and f.place.get(m) == WAITING)) WAITING
      else p
    }
  }
  // 相良の立替に、誰のお金かを答える。
  pure def payer(own: bool, f: Facts, r: Rule): str = {
    val p = f.place.get(1)
    if (not(own) or inside(f, p).exists(isCard)) "事業のお金"
    else if ((r.waitsForCover and not(f.covered)) or NOTICES.exists(n => isCard(n) and f.place.get(n) == WAITING and candidates(f, n).contains(p))) "払い元が未定"
    else "相良のお金"
  }
  // 事実が変わったら、変わった答えだけを一つ足す。
  pure def told(own: bool, f: Facts, list: List[Answer], r: Rule): List[Answer] = {
    val now = payer(own, f, r)
    if (list.length() == 0) list
    else if (list[list.length() - 1].payer == now) list
    else list.append({ no: list.length() + 1, payer: now })
  }
  pure def noticeOf(j: int): int = if (j == 1) 2 else if (j == 2) 2 else if (j == 3) 3 else if (j == 4) 4 else 0

  action init = {
    nondet own = Set(true, false).oneOf()
    val f: Facts = { place: NOTICES.mapBy(n => if (n == 1) 1 else ABSENT), rows: NOTICES.mapBy(n => if (n == 1) 1 else 0), covered: false }
    all {
      ownMoney' = own, facts' = f, answers' = List(), blind' = false,
      jobs' = 1.to(6).mapBy(j => { step: "まだ", seen: f, seenAnswers: List() }),
    }
  }
  action read(j: int): bool = all {
    jobs.get(j).step == "まだ",
    j == 6 implies facts.place.get(2) == WAITING,
    jobs' = jobs.put(j, { step: "読んだ", seen: facts, seenAnswers: answers }),
    ownMoney' = ownMoney, facts' = facts, answers' = answers, blind' = blind,
  }
  action finish(j: int): bool = all { jobs.get(j).step == "読んだ", jobs' = jobs.setBy(j, o => { ...o, step: "済み" }) }
  // 知らせを足し、行き先を決める。明細と、どの日の分まで届いたかを、一緒に確定する。
  action receive(r: Rule, j: int): bool = {
    val n = noticeOf(j)
    val old = jobs.get(j).seen
    val known = facts.rows.get(n) > 0
    val at = if (r.linksFresh) decide(ownMoney, facts, n) else decide(ownMoney, old, n)
    val skip = if (r.onePerNotice) known else old.rows.get(n) > 0
    val after: Facts = if (skip) facts else {
      place: facts.place.set(n, if (known) facts.place.get(n) else at),
      rows: facts.rows.setBy(n, c => c + 1),
      covered: facts.covered or (r.coverTogether and n == 2),
    }
    all {
      j <= 4, n > 0, finish(j), facts' = after, answers' = told(ownMoney, after, answers, r),
      ownMoney' = ownMoney, blind' = blind,
    }
  }
  // 明細を受け取る前に、どの日の分まで届いたかだけを確定する（直す前だけで使う）。
  action coverFirst(r: Rule): bool = {
    val after = { ...facts, covered: true }
    all {
      not(r.coverTogether), not(facts.covered), jobs.get(1).step == "まだ", facts' = after,
      answers' = told(ownMoney, after, answers, r), ownMoney' = ownMoney, blind' = blind, jobs' = jobs,
    }
  }
  // 立替の申請に、最初の答えを返す。
  action answerPayer(r: Rule): bool = {
    val j = jobs.get(5)
    val f = if (r.payerFresh) facts else j.seen
    val list = if (r.payerFresh) answers else j.seenAnswers
    all {
      finish(5), answers' = List({ no: list.length() + 1, payer: payer(ownMoney, f, r) }).foldl(answers, (l, a) => l.append(a)),
      facts' = facts, ownMoney' = ownMoney, blind' = blind,
    }
  }
  // 槙野が答える。自分の領収書が見えていれば、それと同じだと答える。見えていなければ、相良の領収書と同じだと思い込む。
  action answerSame(r: Rule): bool = {
    val old = jobs.get(6).seen
    val changed = candidates(facts, 2) != candidates(old, 2) or facts.place != old.place
    val refuse = r.answersFresh and changed
    val mine = old.place.get(4)
    val after = if (refuse) facts else {
      val to1 = if (mine > 0) mine else 1
      // 選んだ支払いに番号の違う明細があれば、その明細を別の支払いに分ける。
      { ...facts, place: facts.place.setBy(3, p => if (p == to1) 3 else p).set(2, to1) }
    }
    all {
      jobs.get(6).step == "読んだ",
      // 断られたら、見直してから、もう一度答えられる。
      jobs' = jobs.setBy(6, o => { ...o, step: if (refuse) "まだ" else "済み" }),
      facts' = after, answers' = told(ownMoney, after, answers, r), ownMoney' = ownMoney,
      blind' = (blind or (not(refuse) and facts.place.get(4) != ABSENT and old.place.get(4) == ABSENT)),
    }
  }
  action stutter = all { ownMoney' = ownMoney, facts' = facts, answers' = answers, jobs' = jobs, blind' = blind }
  action stepBy(r: Rule): bool = any {
    { nondet j = 1.to(6).oneOf() read(j) },
    { nondet j = 1.to(4).oneOf() receive(r, j) },
    coverFirst(r), answerPayer(r), answerSame(r), stutter,
  }
  action step = stepBy(ALL)

  // 番号の違う二つの明細が、一つの支払いに結び付かない。
  val numbersApart = facts.place.get(2) <= 0 or facts.place.get(2) != facts.place.get(3)
  // 一件の知らせは、一件だけ残る。
  val oneRow = NOTICES.forall(n => facts.rows.get(n) <= 1)
  // 答えた時に無かった知らせを、見ないまま答えが確定しない。
  val answeredSeeing = not(blind)
  // 立替の精算へ伝えた最後の答えは、いまの事実から導く答えと同じである。
  val payerCurrent = answers.length() > 0 implies answers[answers.length() - 1].payer == payer(ownMoney, facts, ALL)
  // 何度目かは、1から順に、一つずつ増える。
  val answersInOrder = answers.indices().forall(i => answers[i].no == i + 1)
  // 明細が届く前に「相良のお金」と答えた後で、同じ支払いの明細が届くことは無い。
  val neverTooEarly = not(answers.indices().exists(i => answers[i].payer == "相良のお金" and facts.rows.get(2) == 0))

  def last(l: List[Answer]): str = l[l.length() - 1].payer
  action start(own: bool): bool = {
    val f: Facts = { place: NOTICES.mapBy(n => if (n == 1) 1 else ABSENT), rows: NOTICES.mapBy(n => if (n == 1) 1 else 0), covered: false }
    all { ownMoney' = own, facts' = f, answers' = List(), blind' = false, jobs' = 1.to(6).mapBy(j => { step: "まだ", seen: f, seenAnswers: List() }) }
  }
  // 番号の違う二件が、どちらも領収書だけの支払いを読んでから確定する。
  run linksTest = start(false).then(read(1)).then(read(3)).then(receive(ALL, 1)).then(receive(ALL, 3))
    .expect(facts.place.get(2) == 1 and facts.place.get(3) == WAITING)
  // 同じ明細を、二つの処理が受け取る。
  run twiceTest = start(false).then(read(1)).then(read(2)).then(receive(ALL, 1)).then(receive(ALL, 2)).expect(facts.rows.get(2) == 1)
  // 槙野が答えている間に、槙野の領収書が見つかる。断られ、見直して答える。
  run answerTest = start(true).then(read(1)).then(receive(ALL, 1)).then(read(5)).then(answerPayer(ALL)).then(read(6))
    .then(read(4)).then(receive(ALL, 4)).then(answerSame(ALL)).expect(facts.place.get(2) == WAITING)
    .then(read(6)).then(answerSame(ALL)).expect(facts.place.get(2) == 4 and last(answers) == "相良のお金")
  // 立替に答えている間に、明細が届く。
  run payerTest = start(true).then(read(5)).then(read(1)).then(receive(ALL, 1)).then(answerPayer(ALL))
    .expect(answers.length() == 1 and last(answers) == "払い元が未定")
}
