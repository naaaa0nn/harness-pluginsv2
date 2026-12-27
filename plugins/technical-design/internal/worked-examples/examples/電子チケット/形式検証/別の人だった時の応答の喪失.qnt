// 湯屋で、先の入場は別の人だったと決めて持ち主を入れる時、返事が失われても、一度だけ入れ、入っていない持ち主を断らないか。
// 確かめる手順：ソフトウェアアーキテクチャの FAIL-10、RULE-12、RULE-14、RULE-16。
//
//   enteredOnce       1回の権利で、持ち主は一度だけ入る
//   everyUseIsOneEntry 使い終えた1回には、持ち主の入場がちょうど対応する。例外は、いま確かめている一件だけである
//   neverTurnedAway   持ち主がまだ入っていないのに、残りが無いと断らない
//
// 権利は1回で、別の人の入場が一件、もう使い終えている。窓口係は、それを別の人だったと決めて、持ち主を入れる。
// 頼みは、冪等キーごとに、何度でも届き、返事は失われる。返事が無ければ、同じ冪等キーで送り直すか、電話などに替えて、新しい冪等キーで頼む。
// 本人は一人、冪等キーは3つまでである。操作を始めた順の扱いは、オンライン入場の応答の喪失.qnt で調べた。
//
//   quint verify "別の人だった時の応答の喪失.qnt" --backend=tlc --invariants enteredOnce everyUseIsOneEntry neverTurnedAway → 違反なし
//   quint test "別の人だった時の応答の喪失.qnt"
module lost_other_answer {
  pure val IDS: Set[int] = Set(1, 2, 3)
  // 本部
  var decided: bool             // 別の人の入場を、使い終えた回数から外した
  var records: int              // 持ち主の入場の記録
  var recordedInside: bool
  var kept: int -> str          // 冪等キーごとに残した答え
  // 途中と、入口
  var asking: Set[int]          // 届きうる頼み。何度でも届く
  var current: int              // 答えを待つ冪等キー。0は無い
  var nextId: int
  var told: str                 // 受け取った答え
  var inside: bool
  var entered: int              // 持ち主が、実際に入った回数

  action init = all { decided' = false, records' = 0, recordedInside' = false, kept' = IDS.mapBy(_ => ""), asking' = Set(), current' = 0, nextId' = 1, told' = "", inside' = false, entered' = 0 }
  action keepHq = all { decided' = decided, records' = records, recordedInside' = recordedInside, kept' = kept }
  action keepGate = all { current' = current, nextId' = nextId, told' = told, inside' = inside, entered' = entered }

  // 頼む。新しい操作か、電話などに替えた時は、新しい冪等キーにする。
  action ask = all { not(inside), told == "", nextId <= 3, asking' = asking.union(Set(nextId)), current' = nextId, nextId' = nextId + 1, told' = "", inside' = inside, entered' = entered, keepHq }
  // 本部が答える。決定、別の人の入場を外すこと、持ち主の入場、残す答えを、一度に確定する。answered が偽なら、返事は失われる。
  action handle(i: int, answered: bool): bool = {
    val older = IDS.exists(j => j > i and kept.get(j) != "")
    val fresh = if (older) "old" else if (recordedInside) "inside" else if (not(decided)) "yes" else "none"
    val says = if (kept.get(i) != "") kept.get(i) else fresh
    val admits = kept.get(i) == "" and fresh == "yes"
    all {
      asking.contains(i), asking' = asking, kept' = kept.set(i, says), decided' = (decided or admits), records' = if (admits) records + 1 else records, recordedInside' = (recordedInside or admits),
      told' = if (answered and i == current and told == "") says else told, current' = current, nextId' = nextId, inside' = inside, entered' = entered,
    }
  }
  action pass = all { told == "yes", inside' = true, entered' = entered + 1, told' = "", current' = 0, nextId' = nextId, asking' = asking, keepHq }
  // まだ入っていないと係が答えれば、残っている記録で通す。
  action passByRecord = all { told == "inside", not(inside), entered < records, inside' = true, entered' = entered + 1, told' = "", current' = 0, nextId' = nextId, asking' = asking, keepHq }
  action refuse = all { Set("none", "inside", "old").contains(told), told == "inside" implies (inside or entered == records), told' = "", current' = 0, nextId' = nextId, inside' = inside, entered' = entered, asking' = asking, keepHq }
  action leave = all { inside, inside' = false, recordedInside' = false, decided' = decided, records' = records, kept' = kept, current' = current, nextId' = nextId, told' = told, entered' = entered, asking' = asking }
  action stutter = all { asking' = asking, keepHq, keepGate }
  action step = {
    nondet i = IDS.oneOf()
    any { ask, handle(i, true), handle(i, false), pass, passByRecord, refuse, leave, stutter }
  }

  val enteredOnce = entered <= 1 and records <= 1
  val everyUseIsOneEntry = entered <= records and (records == entered or current != 0)
  val neverTurnedAway = told == "none" implies entered >= 1

  // 正常に終わった例：決めて入れ、返事が届く。
  run enterTest = init.then(ask).then(handle(1, true)).then(pass).expect(entered == 1 and records == 1)
  // 場面に届いた例：決定と入場は残ったが、返事が失われた。電話に替えると、中にいる記録なので、その記録で通す。
  run lostThenPhoneTest = init.then(ask).then(handle(1, false)).then(ask).then(handle(2, true)).expect(told == "inside").then(passByRecord).expect(entered == 1 and records == 1)
  // 場面に届いた例：入って出た後に、同じ入場についての頼みが、もう一度届く。
  run decidedAgainTest = init.then(ask).then(handle(1, true)).then(pass).then(leave).then(ask).then(handle(2, true)).expect(told == "none" and records == 1)
}
