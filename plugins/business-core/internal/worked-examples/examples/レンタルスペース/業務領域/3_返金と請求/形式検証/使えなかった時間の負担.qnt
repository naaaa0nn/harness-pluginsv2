// 使えなかった時間の知らせ、本人の認め、窓口係の決定、居残りの請求が重なっても、負担額と売上が一つに決まるか。
// 確かめる決まりと、性質の名前：
//   負担額と売上の業務知識「状態不変条件2」「出来事の順序」「使えなかった分の額」   chargeFromAllFacts
//   負担額と売上の業務知識「状態不変条件3」                                       salesOnlyHost
//   負担額と売上の業務知識「使えなかった時間の負担が決まる」                       deskStays
//   負担額と売上の業務知識「居残りの料金を請求する」                               billedOnce
//   返金と請求の永続化 業務制約「同じ差を、二度動かさない」                         gapMovedOnce
//
// どの処理も、読む一歩と確定する一歩に分けた。
// 捨てたもの：サービス料、端数、返金の頼みと答え（減額と返金の重なりで調べる）、使えなかった時間の終わりが後から分かること。
//
//   quint verify "使えなかった時間の負担.qnt" --backend=tlc --invariants chargeFromAllFacts salesOnlyHost deskStays billedOnce gapMovedOnce
//   quint test "使えなかった時間の負担.qnt"
module burden {
  // 利用時間は三つの分で、一分は1。知らせAは入れなかった分0と1、知らせBは入れたが使えなかった分1と2。居残りの料金は2。
  pure val MINUTES = Map("A" -> Set(0, 1), "B" -> Set(1, 2))
  pure val FULL = 10
  pure val FEE = 2
  pure val LIMIT = 4                  // 探索のための上限
  type Op = { kind: str, notice: str, who: str }   // kind は "none"、"notice"、"own"、"desk"、"bill"
  type Facts = { known: Set[str], who: int -> str, byDesk: Set[int], bills: int }

  var facts: Facts
  var charge: int
  var sales: int
  var moved: int                      // 返すと決めた額の合計。請求は負で数える
  var working: str -> { op: Op, facts: Facts, charge: int }
  var lastDesk: int -> str            // 窓口係が最後に決めた負う人（検査のためだけに持つ）
  var started: int                    // 始めた処理の数。探索を限るためだけに持つ

  pure val NONE: Op = { kind: "none", notice: "", who: "" }
  pure val EMPTY: Facts = { known: Set(), who: Map(0 -> "", 1 -> "", 2 -> ""), byDesk: Set(), bills: 0 }

  // 一分を負担額から引くか。だれが負うかが決まるまでは、入れなかった分だけを引く。
  pure def cutsCharge(f: Facts, m: int): bool =
    if (f.who.get(m) == "") f.known.contains("A") and MINUTES.get("A").contains(m) else f.who.get(m).in(Set("host", "operator"))
  pure def chargeOf(f: Facts): int = FULL - 0.to(2).filter(m => cutsCharge(f, m)).size() + FEE * f.bills
  pure def salesOf(f: Facts): int = FULL - 0.to(2).filter(m => f.who.get(m) == "host").size()

  pure def settleOn(f: Facts, n: str, who: str, desk: bool): Facts = {
    ...f,
    who: f.who.keys().mapBy(m => if (MINUTES.get(n).contains(m)) who else f.who.get(m)),
    byDesk: if (desk) f.byDesk.union(MINUTES.get(n)) else f.byDesk,
  }
  // seen は、断るかどうかを見る時に使う事実である。
  pure def allowed(op: Op, seen: Facts): bool = or {
    op.kind == "notice",
    op.kind == "own" and seen.known.contains(op.notice) and MINUTES.get(op.notice).intersect(seen.byDesk) == Set(),
    op.kind == "desk" and seen.known.contains(op.notice),
    op.kind == "bill" and seen.bills == 0,
  }
  pure def after(op: Op, f: Facts): Facts =
    if (op.kind == "notice") { ...f, known: f.known.union(Set(op.notice)) }
    else if (op.kind == "bill") { ...f, bills: f.bills + 1 }
    else settleOn(f, op.notice, op.who, op.kind == "desk")

  action init = all {
    facts' = EMPTY, charge' = FULL, sales' = FULL, moved' = 0,
    working' = Map("p" -> { op: NONE, facts: EMPTY, charge: FULL }, "q" -> { op: NONE, facts: EMPTY, charge: FULL }),
    lastDesk' = EMPTY.who, started' = 0,
  }
  action begin(p: str, op: Op): bool = all {
    working.get(p).op == NONE, allowed(op, facts), started < LIMIT, started' = started + 1,
    working' = working.set(p, { op: op, facts: facts, charge: charge }),
    facts' = facts, charge' = charge, sales' = sales, moved' = moved, lastDesk' = lastDesk,
  }
  action settle(p: str, newFacts: Facts, newCharge: int, before: int): bool = {
    val op = working.get(p).op
    all {
      facts' = newFacts, charge' = newCharge, sales' = salesOf(newFacts), moved' = moved + before - newCharge,
      working' = working.setBy(p, w => { ...w, op: NONE }),
      lastDesk' = if (op.kind == "desk") settleOn({ ...EMPTY, who: lastDesk }, op.notice, op.who, true).who else lastDesk,
      started' = started,
    }
  }
  action drop(p: str): bool = all {
    working' = working.setBy(p, w => { ...w, op: NONE }),
    facts' = facts, charge' = charge, sales' = sales, moved' = moved, lastDesk' = lastDesk, started' = started,
  }
  // 確定する時に、断る条件と、すべての事実を読み直す。
  action commit(p: str): bool = {
    val w = working.get(p)
    all { w.op != NONE, if (allowed(w.op, facts)) settle(p, after(w.op, facts), chargeOf(after(w.op, facts)), charge) else drop(p) }
  }
  action stepWith(finish: str => bool): bool = {
    nondet p = Set("p", "q").oneOf()
    nondet n = Set("A", "B").oneOf()
    nondet owner = Set("host", "guest").oneOf()
    nondet decided = Set("host", "guest", "operator").oneOf()
    any {
      begin(p, { kind: "notice", notice: n, who: "" }),
      begin(p, { kind: "own", notice: n, who: owner }),
      begin(p, { kind: "desk", notice: n, who: decided }),
      begin(p, { kind: "bill", notice: "", who: "" }),
      finish(p),
    }
  }
  action step = stepWith(commit)

  val chargeFromAllFacts = charge == chargeOf(facts)
  // 売上が減るのは、貸す人が負うと決まった分だけである。
  val salesOnlyHost = sales == FULL - 0.to(2).filter(m => facts.who.get(m) == "host").size()
  // 窓口係が決めた分は、後から本人が認めても変わらない。
  val deskStays = 0.to(2).forall(m => lastDesk.get(m) != "" implies facts.who.get(m) == lastDesk.get(m))
  val billedOnce = facts.bills <= 1
  // 返すと決めた額の合計は、払った額と、いまの負担額の差である。
  val gapMovedOnce = moved == FULL - charge

  // 前件に届く例
  pure def noticeOf(n: str): Op = { kind: "notice", notice: n, who: "" }
  pure def deskOf(n: str, w: str): Op = { kind: "desk", notice: n, who: w }
  pure def ownOf(n: str, w: str): Op = { kind: "own", notice: n, who: w }
  pure val BILL: Op = { kind: "bill", notice: "", who: "" }

  // 入れなかった分は先に返り、運営が負うと決まっても、返す額と売上は変わらない。
  run refundThenDecideTest = init.then(begin("p", noticeOf("A"))).then(commit("p"))
    .expect(charge == 8 and sales == 10)
    .then(begin("p", deskOf("A", "operator"))).then(commit("p")).expect(charge == 8 and sales == 10 and moved == 2)
  // 二つの知らせが同じ一分に重なり、二人が同時に確定する。
  run overlapTest = init.then(begin("p", noticeOf("A"))).then(commit("p")).then(begin("p", noticeOf("B"))).then(commit("p"))
    .then(begin("p", deskOf("A", "operator"))).then(begin("q", deskOf("B", "host"))).then(commit("p")).then(commit("q"))
    .expect(charge == 7 and sales == 8 and moved == 3)
  // 貸す人が認めようとしている間に、窓口係が決める。
  run deskFirstTest = init.then(begin("p", noticeOf("A"))).then(commit("p"))
    .then(begin("p", ownOf("A", "host"))).then(begin("q", deskOf("A", "operator"))).then(commit("q")).then(commit("p"))
    .expect(sales == 10 and facts.who.get(0) == "operator")
  // 二人の窓口係が、同じ居残りを同時に請求する。
  run billTwiceTest = init.then(begin("p", BILL)).then(begin("q", BILL)).then(commit("p")).then(commit("q"))
    .expect(charge == 12 and moved == -2)
}
