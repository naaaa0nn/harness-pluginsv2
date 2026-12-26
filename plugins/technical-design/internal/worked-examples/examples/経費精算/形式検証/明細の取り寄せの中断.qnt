// 明細の取り寄せが、途中で止まるか、定刻と手動で重なっても、受け取っていない明細を「届いた」と示さないか。
// 性質と、もとになる決まり：
//   shownDaysAreComplete  NFR-2。「何日の分まで届いた」と示した日までの明細が、すべて残っている
//   nothingSkipped        支払いの確認の結果2。カーソルより前の明細に、残していないものが無い
//   eachRowKeptOnce       支払いの確認の業務知識「知らせ」の同一性。一件の明細は、一件だけ残る
//   twinsJudgedTogether   支払いの確認の業務知識「判定時点」。同時に載った二件は、そろった状態で判定する
//
// 捨てたもの：行き先の判定、金額、番号のある明細。明細は三件、一ページに一件。日付は、11日から13日で表した。
// 前提：カード会社は、同じカーソルに、いつも同じ順で明細を返す。載せた明細は消えない。
//
//   quint verify "明細の取り寄せの中断.qnt" --backend=tlc --step=step --invariants shownDaysAreComplete nothingSkipped eachRowKeptOnce twinsJudgedTogether → 違反なし。設計のとおり
//   quint verify "明細の取り寄せの中断.qnt" --backend=tlc --step=stepPages --invariants twinsJudgedTogether
//     → 違反。一ページずつ確定すると、同時に載った二件の一方だけを先に判定する。
//   quint verify "明細の取り寄せの中断.qnt" --backend=tlc --step=stepPagesDayAny --invariants shownDaysAreComplete
//     → 違反。どのページでも日付を進めると、次のページの明細を、無いものとして扱う。
//   quint verify "明細の取り寄せの中断.qnt" --backend=tlc --step=stepMarkFirst --invariants shownDaysAreComplete
//     → 違反。REQ-2 を外し、カーソルと日付を先に確定すると、止まった時に、残していない明細を「届いた」と示す。
//   quint verify "明細の取り寄せの中断.qnt" --backend=tlc --step=stepMarkFirst --invariants nothingSkipped
//     → 違反。同じく、次の取り寄せが、その明細を飛ばす。
//   quint verify "明細の取り寄せの中断.qnt" --backend=tlc --step=stepRowsFirst --invariants shownDaysAreComplete nothingSkipped eachRowKeptOnce → 違反なし。明細を先に確定するなら、番号をカーソルから決めている限り、重ならない
//   quint verify "明細の取り寄せの中断.qnt" --backend=tlc --step=stepRowsFirstNewNumber --invariants eachRowKeptOnce
//     → 違反。明細を先に確定し、受け渡しの番号を頼むたびに付けると、やり直した明細が二件になる。
//   quint verify "明細の取り寄せの中断.qnt" --backend=tlc --step=stepNoMarkCheck --invariants shownDaysAreComplete nothingSkipped eachRowKeptOnce → 違反なし。カーソルの確認だけを外しても、番号をカーソルから決めていれば、重ならない
//   quint verify "明細の取り寄せの中断.qnt" --backend=tlc --step=stepNewNumberNoCheck --invariants eachRowKeptOnce
//     → 違反。カーソルの確認と、番号の決め方の両方を外すと、定刻と手動の取り寄せで二件になる。
//   quint test "明細の取り寄せの中断.qnt" → 最後まで受け取る例、確定の前に止まる例、重なった取り寄せを拒む例
module statement_pull {
  type Design = {
    batch: str,          // 一度に確定する明細。whole（最後のページまで読んだ全部）、page（一ページずつ）
    together: str,       // 確定の仕方。all（明細、カーソル、「何日の分まで」を一度に）、markFirst（カーソルと日を先に）、rowsFirst（明細を先に）
    dayWhen: str,        // 「何日の分まで」を進める時。last（最後のページまで残した時）、any（どのページでも）
    checksMark: bool,    // 確定する時に、カーソルが、頼んだ時と同じかを確かめる
    numberFrom: str,     // 受け渡しの番号の付け方。mark（始めのカーソルから）、request（頼むたびに新しく）
  }
  pure val DESIGN: Design = { batch: "whole", together: "all", dayWhen: "last", checksMark: true, numberFrom: "mark" }

  // 明細は、カード会社が載せた順に1から3。一ページに一件ずつ届く。
  // 1と2は、貸しスタジオの速報二件で、同時に載る。12日までの利用の分である。3は、13日の利用の分である。
  pure val ROWS: Set[int] = 1.to(3)
  pure val WORKERS: Set[str] = Set("auto", "manual")                 // 定刻の取り寄せと、槙野が押した取り寄せ
  type Reply = { on: bool, mark: int, end: int, day: int, last: bool }   // mark の次から end までの明細。day は、カード会社が「この日の分まで載せた」と答えた日
  pure val NONE: Reply = { on: false, mark: 0, end: 0, day: 0, last: false }
  pure def dayOf(row: int): int = if (row == 3) 13 else 12
  pure def completeDay(n: int): int = if (n == 3) 13 else if (n == 2) 12 else 11

  var listed: int                  // カード会社が載せた件数
  var copies: int -> int           // 経費アプリに残した件数。2は、二件以上
  var mark: int                    // カーソル。ここまで受け取った
  var shownDay: int                // 「何日の分まで届いた」と示し、立替への答えに使う日
  var work: str -> Reply           // 受け取ったが、まだ確定していない明細
  var half: str -> Reply           // 二回に分けて確定する設計で、まだ書いていない残り

  action init = all {
    listed' = 0, copies' = ROWS.mapBy(_ => 0), mark' = 0, shownDay' = 11,
    work' = WORKERS.mapBy(_ => NONE), half' = WORKERS.mapBy(_ => NONE),
  }
  action keepStore = all { copies' = copies, mark' = mark, shownDay' = shownDay, half' = half }
  // カード会社が明細を載せる。連携が止まっている間も載り続け、再開した後にまとめて届く。
  action list = all { listed < 3, listed' = if (listed == 0) 2 else 3, work' = work, keepStore }
  // 明細を頼み、答えを受け取る。答えが失われた時は、何も起きないので、もう一度頼む。
  action ask(d: Design, w: str): bool = {
    val end = if (d.batch == "whole" or mark == listed) listed else mark + 1
    all {
      not(work.get(w).on), not(half.get(w).on),
      work' = work.set(w, { on: true, mark: mark, end: end, day: completeDay(listed), last: end == listed }),
      listed' = listed, keepStore,
    }
  }
  def kept(d: Design, r: Reply): int -> int = ROWS.mapBy(n =>
    if (n <= r.mark or n > r.end) copies.get(n) else if (d.numberFrom == "mark" or copies.get(n) == 0) 1 else 2)
  def dayAfter(d: Design, r: Reply): int = if ((d.dayWhen == "any" or r.last) and r.day > shownDay) r.day else shownDay
  action save(d: Design, w: str): bool = {
    val r = work.get(w)
    all {
      r.on, d.checksMark implies r.mark == mark,
      work' = work.set(w, NONE), listed' = listed,
      if (d.together == "all") all { copies' = kept(d, r), mark' = r.end, shownDay' = dayAfter(d, r), half' = half }
      else if (d.together == "markFirst") all { copies' = copies, mark' = r.end, shownDay' = dayAfter(d, r), half' = half.set(w, r) }
      else all { copies' = kept(d, r), mark' = mark, shownDay' = shownDay, half' = half.set(w, r) },
    }
  }
  action saveRest(d: Design, w: str): bool = {
    val r = half.get(w)
    all {
      r.on, half' = half.set(w, NONE), work' = work, listed' = listed,
      if (d.together == "markFirst") all { copies' = kept(d, r), mark' = mark, shownDay' = shownDay }
      else all { copies' = copies, mark' = r.end, shownDay' = dayAfter(d, r) },
    }
  }
  // 途中で止まる。確定していないものは失われる。カーソルがずれて確定できない明細も、ここで捨てる。
  action stop(w: str): bool = all {
    work.get(w).on or half.get(w).on,
    work' = work.set(w, NONE), half' = half.set(w, NONE), listed' = listed, copies' = copies, mark' = mark, shownDay' = shownDay,
  }
  action stepOf(d: Design): bool = {
    nondet w = WORKERS.oneOf()
    any { list, ask(d, w), save(d, w), saveRest(d, w), stop(w) }
  }
  action step = stepOf(DESIGN)
  action stepPages = stepOf({ ...DESIGN, batch: "page" })
  action stepPagesDayAny = stepOf({ ...DESIGN, batch: "page", dayWhen: "any" })
  action stepMarkFirst = stepOf({ ...DESIGN, together: "markFirst" })
  action stepRowsFirst = stepOf({ ...DESIGN, together: "rowsFirst" })
  action stepRowsFirstNewNumber = stepOf({ ...DESIGN, together: "rowsFirst", numberFrom: "request" })
  action stepNoMarkCheck = stepOf({ ...DESIGN, checksMark: false })
  action stepNewNumberNoCheck = stepOf({ ...DESIGN, checksMark: false, numberFrom: "request" })

  val shownDaysAreComplete = ROWS.forall(r => dayOf(r) <= shownDay implies copies.get(r) >= 1)
  val nothingSkipped = ROWS.forall(r => r <= mark implies copies.get(r) >= 1)
  val eachRowKeptOnce = ROWS.forall(r => copies.get(r) <= 1)
  val twinsJudgedTogether = copies.get(1) >= 1 iff copies.get(2) >= 1

  // 二件を受け取り、次の日に三件めを受け取る。
  run twoDaysTest = init.then(list).then(ask(DESIGN, "auto")).then(save(DESIGN, "auto")).expect(mark == 2 and shownDay == 12)
    .then(list).then(ask(DESIGN, "auto")).then(save(DESIGN, "auto")).expect(shownDay == 13 and ROWS.forall(r => copies.get(r) == 1))
  // 確定する前に止まっても、同じ所から受け取り直せる。
  run stoppedBeforeSaveTest = init.then(list).then(ask(DESIGN, "auto")).then(stop("auto")).expect(mark == 0 and shownDay == 11)
    .then(ask(DESIGN, "auto")).then(save(DESIGN, "auto")).expect(mark == 2 and copies.get(1) == 1 and copies.get(2) == 1)
  // 定刻と手動が同じ明細を受け取ったら、後のほうは確定できない。
  run twoPullsTest = init.then(list).then(ask(DESIGN, "auto")).then(ask(DESIGN, "manual")).then(save(DESIGN, "auto")).then(save(DESIGN, "manual")).fail()
}
