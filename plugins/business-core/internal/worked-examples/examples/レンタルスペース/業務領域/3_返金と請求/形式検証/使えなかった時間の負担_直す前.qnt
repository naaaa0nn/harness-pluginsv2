// 使えなかった時間の負担が重なって決まるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「使えなかった時間の負担.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module burden_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = stepWith(commit)
  // 読んだ時の事実から、負担額と売上を求める。
  action stepAsRead = stepWith(p => {
    val w = working.get(p)
    all { w.op != NONE, if (allowed(w.op, facts)) settle(p, after(w.op, facts), chargeOf(after(w.op, w.facts)), charge) else drop(p) }
  })
  // 返す差を、読んだ時の負担額から求める。
  action stepGapAsRead = stepWith(p => {
    val w = working.get(p)
    all { w.op != NONE, if (allowed(w.op, facts)) settle(p, after(w.op, facts), chargeOf(after(w.op, facts)), w.charge) else drop(p) }
  })
  // 断る条件を、読んだ時の事実で見る。
  action stepCheckAsRead = stepWith(p => {
    val w = working.get(p)
    all { w.op != NONE, settle(p, after(w.op, facts), chargeOf(after(w.op, facts)), charge) }
  })
  // 知らせごとに引く。同じ一分が、二つの知らせで二度引かれる。
  pure def chargePerNotice(f: Facts): int = FULL + FEE * f.bills
    - f.known.fold(0, (acc, n) => acc + MINUTES.get(n).filter(m => if (f.who.get(m) == "") n == "A" else f.who.get(m).in(Set("host", "operator"))).size())
  action stepPerNotice = stepWith(p => {
    val w = working.get(p)
    all { w.op != NONE, if (allowed(w.op, facts)) settle(p, after(w.op, facts), chargePerNotice(after(w.op, facts)), charge) else drop(p) }
  })
  // 運営が負う分も、貸す人の売上から引く。
  action stepOperatorFromSales = stepWith(p => {
    val w = working.get(p)
    val newFacts = after(w.op, facts)
    all { w.op != NONE, if (allowed(w.op, facts)) all {
      facts' = newFacts, charge' = chargeOf(newFacts), moved' = moved + charge - chargeOf(newFacts),
      sales' = FULL - 0.to(2).filter(m => cutsCharge(newFacts, m)).size(),
      working' = working.setBy(p, x => { ...x, op: NONE }), lastDesk' = lastDesk, started' = started,
    } else drop(p) }
  })

  val chargeFromAllFacts = charge == chargeOf(facts)
  // 売上が減るのは、貸す人が負うと決まった分だけである。
  val salesOnlyHost = sales == FULL - 0.to(2).filter(m => facts.who.get(m) == "host").size()
  // 窓口係が決めた分は、後から本人が認めても変わらない。
  val deskStays = 0.to(2).forall(m => lastDesk.get(m) != "" implies facts.who.get(m) == lastDesk.get(m))
  val billedOnce = facts.bills <= 1
  // 返すと決めた額の合計は、払った額と、いまの負担額の差である。
  val gapMovedOnce = moved == FULL - charge
}
