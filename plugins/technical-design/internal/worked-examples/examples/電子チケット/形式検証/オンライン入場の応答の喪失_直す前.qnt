// 設計の参照先 [応答が届かないとき](../機能/湯屋の入場.md#応答が届かないとき)。
// オンライン入場の応答の喪失.qnt の手順を、一つずつ外す。Rules の値が、外したものを表す。stepAsAgreed は、今の設計と同じに動く。
// 状態、操作、性質の意味は、オンライン入場の応答の喪失.qnt と同じである。どの step でどの性質が落ちるかは、検証の記録.md にある。
module lost_answer_before {
  type Rules = {
    entersByRecord: bool,  // まだ通していない人は、残っている記録で通す
    asksPassed: bool,      // 前の入場の記録があれば、足さずに、その人をもう通したかを尋ねる
    namesEntry: bool,      // 係の答えに、どの入場についての答えかを付け、本部が最後の入場と比べる
    matchesId: bool,       // 届いた応答の冪等キーが、いま尋ねている冪等キーと同じときだけ使う
    passesOnce: bool,      // 一つの「入れます」で通すのは、一人だけにする
    knowsId: bool,         // 同じ冪等キーの記録があれば、初回と同じ「入れます」を返す
  }
  pure val DESIGN: Rules = { entersByRecord: true, asksPassed: true, namesEntry: true, matchesId: true, passesOnce: true, knowsId: true }
  pure val IDS: Set[int] = 1.to(3)
  type Entry = { id: int, over: bool }                  // over は、残りが無く、先の入場は別の人だったという決定で入れた。id の0は、別の人の入場
  type Ask = { id: int, seen: int, other: bool }        // seen は、もう通したと係が答えた最後の入場が、何件めか。0 は、まだ答えていない
  type Answer = { id: int, says: str, last: int }       // says は yes（入れます）、prior（前の入場があります）、none（残りがありません）。last は、prior の時の、最後の入場が何件めか

  // 本部
  var issued: int              // 発行した回数
  var log: List[Entry]         // この権利の入場の記録
  // 途中にあるもの
  // 送ったものは残し、いつ届いても、何度届いてもよい。届かないまま残れば、失われたことと同じである。
  var asking: Set[Ask]         // 本部へ向かう尋ね
  var answers: Set[Answer]     // 端末へ向かう応答
  // 湯屋の入口
  var current: Ask             // 入れるかがまだ決まらない尋ね。id の0は無い
  var nextId: int
  var told: Answer             // 係が受け取った答え
  var inside: bool             // 持ち主が、実際に中にいる
  var passed: int -> int       // その冪等キーの記録で、持ち主を実際に通した人数

  pure val NO_ASK: Ask = { id: 0, seen: 0, other: false }
  pure val NO_ANSWER: Answer = { id: 0, says: "", last: 0 }
  action init = {
    nondet n = Set(1, 2, 3).oneOf()
    nondet other = Set(true, false).oneOf()
    initWith(n, other)
  }
  action initWith(n: int, other: bool): bool = all {
    issued' = n, log' = if (other) [{ id: 0, over: false }] else [], asking' = Set(), answers' = Set(),
    current' = NO_ASK, nextId' = 1, told' = NO_ANSWER, inside' = false, passed' = IDS.mapBy(_ => 0),
  }
  action keepHq = all { issued' = issued, log' = log }
  action keepNet = all { asking' = asking, answers' = answers }
  action keepGate = all { current' = current, nextId' = nextId, told' = told, inside' = inside, passed' = passed }

  def recordsOf(i: int): int = log.select(e => e.id == i).length()
  def entered: int = IDS.fold(0, (sum, i) => sum + passed.get(i))
  // 別の人の入場のうち、まだ、持ち主を入れる理由に使っていない件数。係は、事実と違う決定をしない。
  def othersLeft: int = recordsOf(0) - log.select(e => e.over).length()

  action send(a: Ask): bool = all { current' = a, asking' = asking.union(Set(a)), told' = NO_ANSWER, answers' = answers, inside' = inside, passed' = passed, keepHq }
  // 外に立つ持ち主の券を読み、冪等キーを決めて尋ねる。
  action begin = all { not(inside), current.id == 0, nextId <= 3, nextId' = nextId + 1, send({ id: nextId, seen: 0, other: false }) }
  // 応答が無いか、端末が止まったので、同じ端末で尋ね直す。初めに決めて端末に残した、同じ冪等キーを使う。
  action retry = all { current.id != 0, told.says == "", nextId' = nextId, send(current) }
  // 応答が無いので、もう一つの入口か電話に替えて尋ねる。前の冪等キーは引き継げないので、新しく決める。
  action switchWay = all { current.id != 0, told.says == "", nextId <= 3, nextId' = nextId + 1, send({ id: nextId, seen: 0, other: false }) }
  // 前の入場があると答えられ、係が、その人はもう通したと答える。残りが無い時のために、別の人の入場があったかの決定も付ける。
  action sayPassed(rules: Rules): bool = all {
    told.says == "prior", not(rules.entersByRecord) or lastPassed(told.last), nextId' = nextId, send({ id: current.id, seen: told.last, other: othersLeft > 0 }),
  }
  // 何件めかの入場の人を、もう通したか。係は、見て分かる。
  def lastPassed(n: int): bool = { val e = log.nth(n - 1) if (e.id == 0) true else passed.get(e.id) > 0 }

  // 本部が、一件の尋ねに答える。答えと記録は、一緒に確定する。
  action handle(rules: Rules, a: Ask): bool = {
    val n = log.length()
    val answeredFor = if (rules.namesEntry) a.seen == n else a.seen > 0
    val says =
      if (rules.knowsId and recordsOf(a.id) > 0) "yes"
      else if (rules.asksPassed and n > 0 and not(answeredFor)) "prior"
      else if (n >= issued and not(a.other)) "none" else "yes"
    val admits = says == "yes" and not(rules.knowsId and recordsOf(a.id) > 0)
    all {
      asking.contains(a), asking' = asking,
      log' = if (admits) log.append({ id: a.id, over: n >= issued }) else log,
      answers' = answers.union(Set({ id: a.id, says: says, last: if (says == "prior") n else 0 })), issued' = issued, keepGate,
    }
  }
  // 係が、応答を受け取る。
  action receive(rules: Rules, a: Answer): bool = all {
    current.id != 0, told.says == "", answers.contains(a), a.id == current.id or not(rules.matchesId), told' = a,
    answers' = answers, asking' = asking, current' = current, nextId' = nextId, inside' = inside, passed' = passed, keepHq,
  }
  // 受け取った答えが、使う前に端末と一緒に消える。
  action forget = all { told.says != "", told' = NO_ANSWER, current' = current, nextId' = nextId, inside' = inside, passed' = passed, keepNet, keepHq }
  action enter(i: int, after: Ask): bool = all { passed' = passed.setBy(i, n => n + 1), inside' = true, told' = NO_ANSWER, current' = after, nextId' = nextId, keepNet, keepHq }
  action pass(rules: Rules): bool = all { told.says == "yes", enter(current.id, if (rules.passesOnce) NO_ASK else current) }
  // 記録が残ったのに、まだ通していない。係がそう答え、その記録で通す。
  action passByRecord(rules: Rules): bool = all { rules.entersByRecord, told.says == "prior", not(lastPassed(told.last)), enter(log.nth(told.last - 1).id, NO_ASK) }
  // 残りが無いので断るか、入らずに帰る。帰った人は、後でまた来る。
  action goAway = all { current.id != 0, not(inside), current' = NO_ASK, told' = NO_ANSWER, nextId' = nextId, inside' = inside, passed' = passed, keepNet, keepHq }
  action leave = all { inside, inside' = false, current' = current, nextId' = nextId, told' = told, passed' = passed, keepNet, keepHq }
  action stutter = all { keepHq, keepNet, keepGate }

  action stepWith(rules: Rules): bool = any {
    begin, retry, switchWay, sayPassed(rules), all { asking != Set(), nondet a = asking.oneOf() handle(rules, a) },
    all { answers != Set(), nondet a = answers.oneOf() receive(rules, a) }, forget, pass(rules), passByRecord(rules), goAway, leave, stutter,
  }
  action step = stepAsAgreed
  action stepAsAgreed = stepWith(DESIGN)                                  // 何も外さない。どの性質も通る
  action stepNoRecordPass = stepWith({ ...DESIGN, entersByRecord: false })  // まだ通していない人を、もう通したことにして尋ね直す
  action stepPriorNotAsked = stepWith({ ...DESIGN, asksPassed: false })     // 前の入場の記録があっても、尋ねずに足す
  action stepEntryNotNamed = stepWith({ ...DESIGN, namesEntry: false })     // 係の答えが、どの入場についてのものかを比べない
  action stepAnyAnswer = stepWith({ ...DESIGN, matchesId: false })
  action stepPassTwice = stepWith({ ...DESIGN, passesOnce: false })
  action stepIdNotChecked = stepWith({ ...DESIGN, knowsId: false })         // 同じ冪等キーの記録を見ない。前の入場があると答えるので、違反しない

  // 別の人の入場があれば、その分だけ、記録は発行した回数より多くなる。
  val neverMoreThanIssued = entered <= issued and log.length() <= issued + recordsOf(0)
  // 記録一件に、通した一人が対応する。まだ通していない記録は、最後の一件だけにありうる。
  val everyUseIsOneEntry = IDS.forall(i => recordsOf(i) <= 1 and passed.get(i) <= recordsOf(i)) and log.indices().forall(k => k == log.length() - 1 or lastPassed(k + 1))
  // 残りがありませんと断るのは、発行した回数だけ、持ち主が実際に入った後である。
  val neverTurnedAwayWithUsesLeft = told.says == "none" implies entered >= issued
}
