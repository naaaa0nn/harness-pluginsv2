// オンライン入場のエリアで、同じ権利や同じ読み取りについて同時に尋ねられても、残りの回数まで入れるか。
// 決まり：入場の集計の業務知識の「残りを答えて入れる」「残りの回数」と、永続化の「操作が重なったとき」。
//   usedWithinIssued       窓口係が決めた入場を除いて、入場の記録が、発行した回数を超えない
//   beyondOnlyWhenDecided  残りが無いのに残った記録には、先の入場は別の人だったという窓口係の決定がある
//   oneRecordPerRead       一度の読み取りに、記録は一件までである
//   sameAnswerForSameRead  もう入れた読み取りに、「入れません」とは答えない
//   priorShownFirst        前の入場があれば、その人をもう通したと係が答えてから記録する
//   refusedOnlyWhenEmpty   残りがあり、係の答えもそろっているのに断らない
// 尋ねは、判定に使う事実を読む一歩と、記録を足して答える一歩に分けた。間に、別の入口の尋ねが先に確定できる。
module online_asks {
  // read は端末が読み取りごとに付ける番号。told は「前の入場の人はもう通した」という係の答え。desk は「先の入場は別の人だった」という窓口係の決定。
  type Ask = { read: int, told: bool, desk: bool, recorded: bool, room: bool, prior: bool }
  type Entry = { read: int, told: bool, desk: bool, first: bool, room: bool }   // first は前の入場が無かったこと、room は残りがあったこと（検査のためだけに持つ）
  pure val READS: Set[int] = Set(1, 2, 3)
  pure val PAIR: Set[int] = Set(1, 2)
  pure val NO_ASK: Ask = { read: 0, told: false, desk: false, recorded: false, room: false, prior: false }

  var issued: int                // 発行した回数
  var log: List[Entry]           // 入場の記録
  var asks: int -> Ask           // 読み終えて、まだ答えていない尋ね
  var refusedAfterEntry: bool    // もう入れた読み取りに「入れません」と答えた
  var wronglyRefused: bool       // 残りがあり、係の答えもそろっているのに断った
  var plan: str                  // 変えた決まり。初めに一つ選び、変えない

  def count: int = length(log)
  def used: int = if (count < issued) count else issued
  def hasRoom: bool = used < issued
  def recordsOf(r: int): int = log.foldl(0, (n, e) => if (e.read == r) n + 1 else n)

  action init = { nondet n = Set(1, 2).oneOf() nondet p = PLANS.oneOf() initWith(n, p) }
  action initWith(n: int, p: str): bool = all { issued' = n, log' = List(), asks' = PAIR.mapBy(q => NO_ASK), refusedAfterEntry' = false, wronglyRefused' = false, plan' = p }

  // 尋ねの、読む一歩。返事が届かなければ、同じ番号で何度でも尋ねる。
  action readAsk(q: int, r: int, told: bool, desk: bool): bool = all {
    asks.get(q) == NO_ASK, asks' = asks.set(q, { read: r, told: told, desk: desk, recorded: recordsOf(r) > 0, room: hasRoom, prior: count > 0 }),
    issued' = issued, log' = log, refusedAfterEntry' = refusedAfterEntry, wronglyRefused' = wronglyRefused, plan' = plan,
  }
  // 尋ねの、確定する一歩。もう入れた読み取りなら、記録を足さず、前と同じに「入れます」と答える。
  // そうでなければ、前の入場の有無と残りを、確定の時点で確かめる。
  action answer(q: int): bool = {
    val a = asks.get(q)
    val again = if (plan == "readIgnored") false else if (plan == "recordedAsRead") a.recorded else recordsOf(a.read) > 0
    val room = if (plan == "roomAsRead") a.room else hasRoom
    val prior = if (plan == "priorAsRead") a.prior else if (plan == "priorNotShown") false else count > 0
    val decided = a.desk and plan != "deskIgnored" or plan == "deskNotNeeded"
    val ok = not(again) and (not(prior) or a.told) and (room or decided)
    all {
      a != NO_ASK, asks' = asks.set(q, NO_ASK), issued' = issued, plan' = plan,
      log' = if (ok) log.append({ read: a.read, told: a.told, desk: a.desk, first: count == 0, room: hasRoom }) else log,
      refusedAfterEntry' = (refusedAfterEntry or (not(again) and not(ok) and recordsOf(a.read) > 0)),
      wronglyRefused' = (wronglyRefused or (not(ok) and recordsOf(a.read) == 0 and (count == 0 or a.told) and (hasRoom or a.desk))),
    }
  }
  action step = {
    nondet q = PAIR.oneOf()
    nondet r = READS.oneOf()
    nondet told = Set(true, false).oneOf()
    nondet desk = Set(true, false).oneOf()
    any { readAsk(q, r, told, desk), answer(q) }
  }

  def all_(f: (Entry) => bool): bool = log.foldl(true, (b, e) => b and f(e))
  val usedWithinIssued = used <= issued and log.foldl(0, (n, e) => if (e.desk and not(e.room)) n else n + 1) <= issued
  val beyondOnlyWhenDecided = all_(e => e.room or e.desk)
  val oneRecordPerRead = READS.forall(r => recordsOf(r) <= 1)
  val sameAnswerForSameRead = not(refusedAfterEntry)
  val priorShownFirst = all_(e => e.first or e.told)
  val refusedOnlyWhenEmpty = not(wronglyRefused)

  // 変えた決まり。どの検査も、--step で一つを選ぶ。
  pure val PLANS: Set[str] = Set("asAgreed", "roomAsRead", "recordedAsRead", "readIgnored", "priorAsRead", "priorNotShown", "deskIgnored", "deskNotNeeded")
  action stepAsAgreed = all { plan == "asAgreed", step }               // 決まりを変えない。どの性質も通る
  action stepRoomAsRead = all { plan == "roomAsRead", step }           // 残りを、読んだ時の値で決める
  action stepRecordedAsRead = all { plan == "recordedAsRead", step }   // 同じ読み取りの記録が無いことを、読んだ時の値で決める
  action stepReadIgnored = all { plan == "readIgnored", step }         // 同じ読み取りかを見分けない
  action stepPriorAsRead = all { plan == "priorAsRead", step }         // 前の入場の有無を、読んだ時の値で決める
  action stepPriorNotShown = all { plan == "priorNotShown", step }     // 前の入場を示さずに記録する
  action stepDeskIgnored = all { plan == "deskIgnored", step }         // 窓口係が決めても、残りが無ければ断る
  action stepDeskNotNeeded = all { plan == "deskNotNeeded", step }     // 残りが無くても、決定なしに入れる
}
