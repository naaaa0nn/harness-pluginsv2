// オンライン入場の尋ねや応答が、失われ、遅れ、二度届いても、使った1回と実際の入場が一対一に対応するか。設計の手順をすべて守る場合。
// 確かめる失敗：ソフトウェアアーキテクチャの FAIL-10。破れうる業務の決まりと、性質の名前：
//   RULE-19「使い終えた回数は、発行した回数を超えない」                          neverMoreThanIssued
//   RULE-16「入場の記録一件は、人が一人、一度入ったことを表す」                    everyUseIsOneEntry
//       使い終えた1回には、通した一人がちょうど対応する。例外は、係がまだ通していない、いま確かめている一人の入場だけである
//   RULE-10「残りのある持ち主を断らない」                                      neverTurnedAwayWithUsesLeft
//
// 業務の決まりに無く、設計にあるもの：冪等キー、途中にある尋ねと応答、残した初回の答え、操作を始めた順、尋ね直し、別の入口や電話への切り替え。
// 尋ねる、本部が確定する、応答を受け取る、人を通すことを、別の一歩にした。尋ねは、本人が入って出た後にも届く。
// 捨てたもの：ほかの権利、外側のエリア、時刻、先の入場を別の人だったと決めて入れること。操作を始めた時刻の前後は、冪等キーの大小で表した。本人は一人で、発行した回数は1回か2回、冪等キーは3つまでである。
// 顔の照合があるので、中にいる本人の券で別の人が尋ねる場合は除いた。電話の応答が聞こえないことも、応答が失われることに含む。
//
//   quint verify "オンライン入場の応答の喪失.qnt" --backend=tlc --invariants neverMoreThanIssued everyUseIsOneEntry neverTurnedAwayWithUsesLeft → 違反なし
//   quint test "オンライン入場の応答の喪失.qnt" → 尋ね直しと切り替えが最後まで終わる例と、拒む例
module lost_answer {
  type Rules = {
    entersByRecord: bool,  // 「まだ中にいます」と答えられても、その入場でまだ入っていないと係が見て分かれば、その記録で通す
    dropsOlder: bool,      // 後から始めた操作に答えた後は、それより前に始めた操作の尋ねが届いても、入場にしない
    savedTogether: bool,   // 初回の答えと入場の記録を、一緒に確定する
    keepsRefusal: bool,    // 拒んだ答えも初回の答えとして残し、同じ冪等キーには同じ答えを返す
    matchesId: bool,       // 届いた応答の冪等キーが、いま尋ねている冪等キーと同じときだけ使う
    passesOnce: bool,      // 一つの「入れます」で通すのは、一人だけにする
  }
  pure val DESIGN: Rules = { entersByRecord: true, dropsOlder: true, savedTogether: true, keepsRefusal: true, matchesId: true, passesOnce: true }
  pure val IDS: Set[int] = 1.to(3)
  type Answer = { id: int, says: str }          // says は yes（入れます）、inside（まだ中にいます）、none（残りがありません）、old（古い尋ねです）

  // 本部
  var issued: int              // 発行した回数
  var records: int -> int      // 冪等キーごとの、使い終えたと数えた入場の記録の数
  var firstAnswer: int -> str  // 冪等キーごとに残した、初回の答え。"" はまだ無い
  var recordedInside: bool     // 記録では、本人が湯屋の中にいる
  // 途中にあるもの
  var asking: Set[int]         // 本部へ向かう尋ね。遅れても、二度届いても、失われてもよい
  var answers: Set[Answer]     // 端末へ向かう応答
  // 湯屋の入口
  var current: int             // 入れるかがまだ決まらない冪等キー。0 は無い
  var nextId: int
  var told: str                // 係が受け取った答え
  var inside: bool             // 本人が、実際に中にいる
  var passed: int -> int       // その冪等キーの答えで、実際に通した人数

  action init = { nondet n = Set(1, 2).oneOf() initWith(n) }
  action initWith(n: int): bool = all {
    issued' = n, records' = IDS.mapBy(_ => 0), firstAnswer' = IDS.mapBy(_ => ""), recordedInside' = false,
    asking' = Set(), answers' = Set(), current' = 0, nextId' = 1, told' = "", inside' = false, passed' = IDS.mapBy(_ => 0),
  }
  action keepHq = all { issued' = issued, records' = records, firstAnswer' = firstAnswer, recordedInside' = recordedInside }
  action keepNet = all { asking' = asking, answers' = answers }
  action keepGate = all { current' = current, nextId' = nextId, told' = told, inside' = inside, passed' = passed }

  def uses: int = IDS.fold(0, (sum, i) => sum + records.get(i))
  def entered: int = IDS.fold(0, (sum, i) => sum + passed.get(i))

  // 外に立つ本人の券を読み、冪等キーを決めて尋ねる。
  action newId: bool = all { nextId <= 3, current' = nextId, nextId' = nextId + 1, asking' = asking.union(Set(nextId)), told' = "" }
  action begin = all { not(inside), current == 0, newId, answers' = answers, inside' = inside, passed' = passed, keepHq }
  action askWith(same: bool): bool = all {
    current != 0, told == "",
    if (same) all { current' = current, nextId' = nextId, asking' = asking.union(Set(current)), told' = "" } else newId,
    answers' = answers, inside' = inside, passed' = passed, keepHq,
  }
  // 応答が無いか、端末が止まったので、同じ端末で尋ね直す。初めに決めて端末に残した、同じ冪等キーを使う。
  action retry: bool = askWith(true)
  // 応答が無いので、もう一つの入口、電話、QR に替えて尋ねる。前の冪等キーは引き継げないので、新しく決める。
  action switchWay: bool = askWith(false)

  // 本部が、一件の尋ねに答える。stays なら、同じ尋ねがもう一度届く。
  action handle(rules: Rules, i: int, stays: bool): bool = {
    val before = firstAnswer.get(i)
    val older = IDS.exists(j => j > i and firstAnswer.get(j) != "")   // 冪等キーの順は、操作を始めた順である
    val fresh = if (rules.dropsOlder and older) "old" else if (recordedInside) "inside" else if (uses >= issued) "none" else "yes"
    val says = if (before != "") before else fresh
    val admits = before == "" and fresh == "yes"
    all {
      asking.contains(i), asking' = if (stays) asking else asking.exclude(Set(i)),
      answers' = answers.union(Set({ id: i, says: says })),
      records' = if (admits) records.setBy(i, n => n + 1) else records, recordedInside' = (recordedInside or admits),
      firstAnswer' = if (admits and not(rules.savedTogether)) firstAnswer
        else if (says != "yes" and not(rules.keepsRefusal)) firstAnswer else firstAnswer.set(i, says),
      issued' = issued, keepGate,
    }
  }
  // 初回の答えを、入場の記録と別に確定する案だけで起きる。
  action saveAnswerLater(rules: Rules, i: int): bool = all {
    not(rules.savedTogether), records.get(i) > 0, firstAnswer.get(i) == "", firstAnswer' = firstAnswer.set(i, "yes"),
    issued' = issued, records' = records, recordedInside' = recordedInside, keepNet, keepGate,
  }
  action lose = all {
    any {
      all { asking != Set(), nondet i = asking.oneOf() asking' = asking.exclude(Set(i)), answers' = answers },
      all { answers != Set(), nondet a = answers.oneOf() answers' = answers.exclude(Set(a)), asking' = asking },
    }, keepHq, keepGate,
  }
  // 係が、応答を受け取る。
  action receive(rules: Rules): bool = all {
    current != 0, told == "", answers != Set(),
    nondet a = answers.oneOf()
    all { a.id == current or not(rules.matchesId), told' = a.says, answers' = answers.exclude(Set(a)) },
    asking' = asking, current' = current, nextId' = nextId, inside' = inside, passed' = passed, keepHq,
  }
  // 受け取った答えが、使う前に端末と一緒に消える。
  action forget = all { told != "", told' = "", current' = current, nextId' = nextId, inside' = inside, passed' = passed, keepNet, keepHq }
  action pass(rules: Rules): bool = all {
    told == "yes", told' = "", passed' = passed.setBy(current, n => n + 1), inside' = true,
    current' = if (rules.passesOnce) 0 else current, nextId' = nextId, keepNet, keepHq,
  }
  // 記録が残ったのに、まだ通していない入場。係は、本人がその入場で入っていないことを見て分かる。
  def notEntered: Set[int] = IDS.filter(i => records.get(i) > passed.get(i))
  action passByRecord(rules: Rules): bool = all {
    rules.entersByRecord, told == "inside", not(inside), notEntered != Set(),
    nondet i = notEntered.oneOf() passed' = passed.setBy(i, n => n + 1),
    told' = "", inside' = true, current' = 0, nextId' = nextId, keepNet, keepHq,
  }
  // 断る。記録では中にいる本人が、入ってから出て、外に立っていれば、係が退場を補う。
  action refuse(rules: Rules): bool = all {
    told.in(Set("inside", "none")), told == "inside" and rules.entersByRecord implies notEntered == Set(), told' = "", current' = 0, nextId' = nextId, inside' = inside, passed' = passed, keepNet,
    recordedInside' = if (told == "inside" and not(inside)) false else recordedInside,
    issued' = issued, records' = records, firstAnswer' = firstAnswer,
  }
  // 本人が出る。退場の記録は、残ることも、落ちることもある。
  action leave(kept: bool): bool = all {
    inside, inside' = false, recordedInside' = (recordedInside and not(kept)),
    issued' = issued, records' = records, firstAnswer' = firstAnswer, current' = current, nextId' = nextId, told' = told, passed' = passed, keepNet,
  }
  action stutter = all { keepHq, keepNet, keepGate }

  action stepWith(rules: Rules): bool = {
    nondet i = IDS.oneOf()
    nondet p = Set(true, false).oneOf()
    any { begin, retry, switchWay, handle(rules, i, p), saveAnswerLater(rules, i), lose, receive(rules), forget, pass(rules), passByRecord(rules), refuse(rules), leave(p), stutter }
  }
  action step = stepWith(DESIGN)

  val neverMoreThanIssued = entered <= issued and uses <= issued
  val everyUseIsOneEntry = IDS.forall(i => and {
    records.get(i) <= 1, passed.get(i) <= records.get(i), records.get(i) == passed.get(i) or current != 0,
  }) and uses - entered <= 1
  // 残りがありませんと断るのは、発行した回数だけ実際に入った後である。
  val neverTurnedAwayWithUsesLeft = told == "none" implies entered >= issued

  // 前件に届く例
  action answered(i: int): bool = handle(DESIGN, i, false).then(receive(DESIGN))
  run twoVisitsTest = initWith(2).then(begin).then(answered(1)).then(pass(DESIGN)).then(leave(true)).then(begin).then(answered(2)).then(pass(DESIGN)).expect(entered == 2 and uses == 2)
  // FAIL-10 の図。記録は確定したが、応答だけが失われる。同じ冪等キーで尋ね直して入る。
  run lostAnswerTest =
    initWith(1).then(begin).then(handle(DESIGN, 1, false)).then(lose).expect(uses == 1 and entered == 0 and answers == Set())
      .then(retry).then(answered(1)).then(pass(DESIGN)).expect(uses == 1 and entered == 1)
  // 尋ねが途中で止まったまま電話に替えて入り、出た後で、止まっていた尋ねが届く。
  run lateAskAfterLeavingTest =
    initWith(2).then(begin).then(switchWay).then(answered(2)).then(pass(DESIGN)).then(leave(true))
      .expect(asking == Set(1) and not(recordedInside)).then(handle(DESIGN, 1, false)).expect(uses == 1 and entered == 1)
  // RULE-16：判子の答えだけが届かず、係が QR に替えて尋ねる。「まだ中にいます」と答えられ、その記録で通す。
  run stampAnswerLostTest =
    initWith(2).then(begin).then(handle(DESIGN, 1, false)).then(lose).then(switchWay).then(answered(2)).expect(told == "inside" and uses == 1)
      .then(passByRecord(DESIGN)).expect(uses == 1 and entered == 1 and inside)
  // 退場の記録が落ち、断られた本人に係が退場を補う。その後に、断った尋ねがもう一度届いても、1回は減らない。
  run refusedAskArrivesAgainTest =
    initWith(2).then(begin).then(answered(1)).then(pass(DESIGN)).then(leave(false)).then(begin).then(handle(DESIGN, 2, true)).then(receive(DESIGN)).expect(told == "inside")
      .then(refuse(DESIGN)).then(handle(DESIGN, 2, false)).expect(uses == 1)
  // 残りを使い切った人は、入れない。
  run noUsesLeftTest = initWith(1).then(begin).then(answered(1)).then(pass(DESIGN)).then(leave(true)).then(begin).then(answered(2)).expect(told == "none").then(pass(DESIGN)).fail()
  // 前の操作の応答が遅れて届いても、いまの操作の答えとして使えない。
  run lateAnswerIgnoredTest =
    initWith(1).then(begin).then(handle(DESIGN, 1, true)).then(receive(DESIGN)).then(handle(DESIGN, 1, false)).then(pass(DESIGN)).then(leave(true)).then(begin)
      .expect(answers == Set({ id: 1, says: "yes" })).then(receive(DESIGN)).fail()
}
