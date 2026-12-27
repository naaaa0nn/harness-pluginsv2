// 別の人だった時の応答の喪失.qnt の手順を、一つずつ変える。w が、変えた手順の名前である。asAgreed は、今の設計と同じに動く。
// 状態と性質の意味は、別の人だった時の応答の喪失.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module lost_other_answer_before {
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
  action handle(w: str, i: int, answered: bool): bool = {
    val older = IDS.exists(j => j > i and kept.get(j) != "")
    val fresh = if (older) "old" else if (recordedInside) "inside" else if (not(decided) or w == "decideAgain") "yes" else "none"
    val before = if (w == "answerNotKept") "" else kept.get(i)
    val says = if (before != "") before else fresh
    val admits = before == "" and fresh == "yes"
    all {
      asking.contains(i), asking' = asking, kept' = kept.set(i, says), decided' = (decided or admits), records' = if (admits) records + 1 else records, recordedInside' = (recordedInside or admits),
      told' = if (answered and i == current and told == "") says else told, current' = current, nextId' = nextId, inside' = inside, entered' = entered,
    }
  }
  action pass = all { told == "yes", inside' = true, entered' = entered + 1, told' = "", current' = 0, nextId' = nextId, asking' = asking, keepHq }
  // まだ入っていないと係が答えれば、残っている記録で通す。
  action passByRecord(w: str): bool = all { w != "noRecordPass", told == "inside", not(inside), entered < records, inside' = true, entered' = entered + 1, told' = "", current' = 0, nextId' = nextId, asking' = asking, keepHq }
  action refuse(w: str): bool = all { Set("none", "inside", "old").contains(told), w == "noRecordPass" or (told == "inside" implies (inside or entered == records)), told' = "", current' = 0, nextId' = nextId, inside' = inside, entered' = entered, asking' = asking, keepHq }
  action leave = all { inside, inside' = false, recordedInside' = false, decided' = decided, records' = records, kept' = kept, current' = current, nextId' = nextId, told' = told, entered' = entered, asking' = asking }
  action stutter = all { asking' = asking, keepHq, keepGate }
  // 決定だけを先に確定する。間で止まると、決定だけが残る。
  action decideOnly(w: str, i: int): bool = all { w == "decisionFirst", asking.contains(i), kept.get(i) == "", not(decided), decided' = true, records' = records, recordedInside' = recordedInside, kept' = kept, asking' = asking, keepGate }
  action plan(w: str): bool = {
    nondet i = IDS.oneOf()
    any { ask, handle(w, i, true), handle(w, i, false), decideOnly(w, i), pass, passByRecord(w), refuse(w), leave, stutter }
  }
  action step = stepAsAgreed
  action stepAsAgreed = plan("asAgreed")              // 手順を変えない。どの性質も通る
  action stepDecisionFirst = plan("decisionFirst")    // 決定を、入場と別に、先に確定する
  action stepDecideAgain = plan("decideAgain")        // 同じ入場を、もう一度別の人だったと決めて入れる
  action stepAnswerNotKept = plan("answerNotKept")    // 冪等キーに残した答えを見ずに、届くたびに判定する
  action stepNoRecordPass = plan("noRecordPass")      // まだ入っていない人を、その記録で通さず断る

  val enteredOnce = entered <= 1 and records <= 1
  val everyUseIsOneEntry = entered <= records and (records == entered or current != 0)
  val neverTurnedAway = told == "none" implies entered >= 1
}
