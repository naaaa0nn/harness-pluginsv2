// 下見の記録、入場方法、定員、端末と人数計の機種を試した結果が重なって変わっても、条件のそろわない券を売り始めないか。
// 決まりと性質：
//   入場方法の業務知識「売り始められる条件」、BDD-EVENT-SETTINGS-023、024、025 → soldOnlyWhenReady、refusedOnlyWhenNotReady
//
// 記録を直すことと、入場方法を変えることは、一歩で確定する。売り始めることは、「読む」と「確定する」の二歩に分ける。
// 確定の時点の記録が、読んだ記録と違えば拒む。
//
// 写さないもの：券の種類の中身（「外側の権利の重なり.qnt」「日ごとの権利の重なり.qnt」で調べる）、紙の QR と顔（「認証手段の組み合わせ.als」で調べる）。
// エリアは一つ、日は一日である。安全に立てる人数は1人か2人、定員は無し（0）か、1人か2人である。
//
//   soldOnlyWhenReady       売り始めた時点の記録は、条件をすべて満たしている
//   refusedOnlyWhenNotReady 売り始めを断ったのは、条件がそろわないか、読んだ後に記録が変わった時だけである
module ready_for_sale {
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
  action step = {
    any { changeAny, readForStart, confirmStart, stutter }
  }

  val soldOnlyWhenReady = soldWith.forall(f => ready(f))
  val refusedOnlyWhenNotReady = not(needless)

  // 前件に届く例
  // 前方エリア：定員を決め、端末の機種が確かめに通ると、売り始められる。
  run frontAreaReadyTest =
    init.then(change({ ...now, limit: 1 })).then(change({ ...now, terminal: true })).then(readForStart).then(confirmStart).expect(onSale and soldOnlyWhenReady)
  // BDD-EVENT-SETTINGS-023：端末の機種が通っていなければ、売り始められない。
  run terminalNotPassedTest = init.then(change({ ...now, limit: 1 })).then(readForStart).fail()
  // BDD-EVENT-SETTINGS-024：定員が決まっていなければ、売り始められない。
  run noLimitTest = init.then(change({ ...now, terminal: true })).then(readForStart).fail()
  // 本部のシステムが試しに通っていなければ、売り始められない。
  run systemNotPassedTest =
    init.then(change({ ...now, limit: 1 })).then(change({ ...now, terminal: true })).then(change({ ...now, system: false })).then(readForStart).fail()
  // BDD-EVENT-SETTINGS-025：読んだ後に、入口が二つあったと下見の記録が直ると、売り始めを拒む。
  run surveyFixedTest =
    init.then(change({ ...now, limit: 1 })).then(change({ ...now, terminal: true })).then(readForStart)
      .then(change({ ...now, manyGates: true })).then(confirmStart).expect(not(onSale) and reading == Set())
}
