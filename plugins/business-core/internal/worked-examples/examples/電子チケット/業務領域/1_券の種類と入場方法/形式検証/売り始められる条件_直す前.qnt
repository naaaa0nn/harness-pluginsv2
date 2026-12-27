// 売り始められる条件.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module ready_for_sale_before {
  type Facts = {
    offlineGate: bool,    // 下見の記録：本部と通信できない入口がある
    manyGates: bool,      // 下見の記録：入口が二つ以上ある
    crowded: bool,        // 下見の記録：混雑で人が倒れる危険がある
    safe: int,            // 下見の記録：安全に立てる人数
    offline: bool,        // 入場方法：オフライン入場を認める
    stamp: bool,          // 入場方法：スタンプを認める
    limit: int,           // 定員。0 は、決まっていない
    terminal: bool,       // 端末の機種を試した結果：どの入口で使う機種も通った
    meter: bool,          // 人数計の機種を試した結果：通った
    system: bool,         // 本部のシステムを試した結果：通った
  }
  var now: Facts
  var reading: Set[Facts]   // 確定を待つ売り始めが読んだ記録
  var onSale: bool
  var soldWith: Set[Facts]  // 売り始めた時点の記録
  var needless: bool        // 条件がそろい、記録も変わっていないのに断った（検査のためだけに持つ）

  pure def ready(f: Facts): bool = and {
    f.offlineGate implies f.offline,
    f.offline implies not(f.stamp),
    f.crowded implies (not(f.stamp) and not(f.offline and f.manyGates) and f.limit > 0 and f.limit <= f.safe),
    f.offline implies f.terminal,
    f.stamp implies f.meter,
    f.system,
  }

  action init = all {
    now' = { offlineGate: true, manyGates: false, crowded: true, safe: 1, offline: true, stamp: false, limit: 0, terminal: false, meter: false, system: true },
    reading' = Set(), onSale' = false, soldWith' = Set(), needless' = false,
  }
  // どの記録も、売り始めるまでは、一つずつ直せる。
  action change(f: Facts): bool = all {
    not(onSale), now' = f, reading' = reading, onSale' = onSale, soldWith' = soldWith, needless' = needless,
  }
  action changeAny = {
    nondet b = Set(true, false).oneOf()
    nondet n = Set(1, 2).oneOf()
    any {
      change({ ...now, offlineGate: b }), change({ ...now, manyGates: b }), change({ ...now, crowded: b }), change({ ...now, safe: n }),
      change({ ...now, offline: b }), change({ ...now, stamp: b }), change({ ...now, terminal: b }), change({ ...now, meter: b }), change({ ...now, system: b }),
      all { n > now.limit, change({ ...now, limit: n }) },
    }
  }
  action readForStart = all {
    not(onSale), reading == Set(), ready(now), reading' = Set(now), now' = now, onSale' = onSale, soldWith' = soldWith, needless' = needless,
  }
  action start = all { onSale' = true, soldWith' = Set(now), reading' = Set(), now' = now, needless' = needless }
  action refuse(f: Facts): bool = all {
    onSale' = onSale, soldWith' = soldWith, reading' = Set(), now' = now, needless' = (needless or (f == now and ready(now))),
  }
  // 読んだ記録が変わっていれば拒む。
  action confirmStart = {
    nondet f = reading.oneOf()
    if (f == now) start else refuse(f)
  }
  action stutter = all { now' = now, reading' = reading, onSale' = onSale, soldWith' = soldWith, needless' = needless }
  // 今の決まりのまま。
  action stepAsAgreed = {
    any { changeAny, readForStart, confirmStart, stutter }
  }
  action step = stepAsAgreed

  // 読んだ後に記録が変わっていても、そのまま売り始める。
  action confirmStale = all { reading != Set(), start }
  action stepStaleStart = {
    any { changeAny, readForStart, confirmStale, stutter }
  }
  // 条件を一つ、確かめずに読む。
  action readWithout(ok: bool): bool = all {
    not(onSale), reading == Set(), ok, reading' = Set(now), now' = now, onSale' = onSale, soldWith' = soldWith, needless' = needless,
  }
  // オフラインの入口があるかを、下見の記録で確かめない。
  action stepNoSurvey = {
    any { changeAny, readWithout(ready({ ...now, offlineGate: false })), confirmStart, stutter }
  }
  // 入口の数を、下見の記録で確かめない。
  action stepNoGates = {
    any { changeAny, readWithout(ready({ ...now, manyGates: false })), confirmStart, stutter }
  }
  // 混雑で人が倒れる危険のあるエリアでも、オンライン入場ならスタンプを認める。
  action stepNoStamp = {
    any { changeAny, readWithout(ready(if (now.crowded and not(now.offline)) { ...now, stamp: false } else now)), confirmStart, stutter }
  }
  // 定員が決まっているかを確かめない。
  action stepNoLimit = {
    any { changeAny, readWithout(ready(if (now.limit == 0) { ...now, limit: 1 } else now)), confirmStart, stutter }
  }
  // 定員が、安全に立てる人数以下かを確かめない。
  action stepNoSafe = {
    any { changeAny, readWithout(ready({ ...now, safe: 2 })), confirmStart, stutter }
  }
  // 端末の機種が確かめに通ったかを見ない。
  action stepNoTerminal = {
    any { changeAny, readWithout(ready({ ...now, terminal: true })), confirmStart, stutter }
  }
  // 人数計の機種が確かめに通ったかを見ない。
  action stepNoMeter = {
    any { changeAny, readWithout(ready({ ...now, meter: true })), confirmStart, stutter }
  }
  // 本部のシステムが試しに通ったかを見ない。
  action stepNoSystem = {
    any { changeAny, readWithout(ready({ ...now, system: true })), confirmStart, stutter }
  }

  val soldOnlyWhenReady = soldWith.forall(f => ready(f))
  val refusedOnlyWhenNotReady = not(needless)
}
